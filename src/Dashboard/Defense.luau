local Defense = {}
local priority = {"might","frenzy","finisher","quickcast","fortitude","reinforcements"}

function Defense.card(offer, preferred)
    if not offer or offer.chosen or not offer.runId or not offer.wave or not offer.choices then return end
    if preferred and table.find(offer.choices,preferred) then return preferred end
    for _,id in ipairs(priority) do
        if table.find(offer.choices,id) then return id end
    end
    return offer.choices[1]
end

function Defense.action(v, wave, offer, available, now, outcome, occupied)
    if not v.defense then return end
    if outcome=="victory" or outcome=="defeat" then
        if v.defenseRetry then return "retry" end
        return
    end
    if offer and not offer.chosen then
        if v.defenseCards then
            local card=Defense.card(offer,v.defensePreferred)
            if card then return "card",card end
        end
        return
    end
    if not occupied and v.defenseWaves and wave and wave>0 and available and available>0 and now>=available then return "wave" end
end

-- Let the server receive a long move before ordering a newly selected pack.
-- Re-evaluate on the normal combat path so stale targets never get delayed orders.
function Defense.settle(distance, selectedAt, now, lastOrder)
    if distance > 40 and selectedAt == now then
        return math.min(now + 0.4, math.max(now + 0.15, lastOrder + 1))
    end
end

function Defense.crystal(map)
    local lanes=map and map:FindFirstChild("Lanes")
    local bridge=lanes and lanes:FindFirstChild("Bridge")
    local goal=bridge and bridge:FindFirstChild("2")
    return goal and goal.Position
end

function Defense.resume(v)
    if not v.defense then return "" end
    return string.format([[

local hub=getgenv().AnimeChampionsDashboard
if hub and hub.audit and hub.audit().mode=="defense" then
    hub.setOption("defensePreferred",%q)
    hub.setOption("defenseCards",%s)
    hub.setOption("defenseWaves",%s)
    hub.setOption("defenseRetry",%s)
    hub.setOption("defense",true)
end
]],v.defensePreferred or "might",tostring(v.defenseCards==true),tostring(v.defenseWaves==true),tostring(v.defenseRetry==true))
end

function Defense.new()
    local r=game.ReplicatedStorage
    local peek=require(r.Packages.Fusion).peek
    local globals=require(r.Client.services.ClientUIService.UIGlobals)
    local results=require(r.Client.services.ClientMatchResultsService)
    local network=require(r.Network)
    local self={}
    function self:reset()
        self.key=nil
        self.attempts=0
        self.nextAt=0
        self.finished=nil
    end
    self:reset()
    function self:update(v,now,run,occupied)
        local wave=peek(globals.DefenseWaveNumber) or 0
        local lives=peek(globals.DefenseLives)
        local cap=peek(globals.DefenseMaxLives)
        local offer=peek(globals.DefenseOffer)
        local available=peek(globals.DefenseNextWaveAvailableAt)
        local time=workspace:GetServerTimeNow()
        local outcome=peek(results.Outcome) or (run.snapshot and run.snapshot.status)
        local ended=outcome=="victory" or outcome=="defeat"
        local action,card=Defense.action(v,wave,offer,available,time,outcome,occupied)
        local label="Wave "..wave.." | Crystal "..(lives or "?").."/"..(cap or "?")
        if ended then
            self.finished=self.finished or now
            label..=action and " | Retry" or " | Finished"
        elseif offer and not offer.chosen then
            label..=" | "..(card or "Choose a card")
        elseif available and available>0 then
            label..=occupied and " | Clearing" or " | Next wave "..math.max(0,math.ceil(available-time)).."s"
        end
        if not action then self:reset(); return label,ended end
        local key=action.."/"..wave.."/"..tostring(offer and offer.runId)
        if key~=self.key then self.key=key; self.attempts=0; self.nextAt=0 end
        if now>=self.nextAt and self.attempts<3 then
            if action=="retry" and (now-self.finished<2 or not peek(results.HasMatchResults)) then return label,ended end
            self.attempts+=1
            self.nextAt=now+3
            if action=="card" then
                network.Defense_PickCard:FireServer(offer.runId,offer.wave,card)
            elseif action=="wave" then
                network.Defense_RequestNextWave:FireServer(wave)
            else
                results.SetVote("retry")
                self.nextAt=math.huge
            end
            self.last=action.."/"..(card or wave)
        end
        return label,ended
    end
    return self
end
return Defense
