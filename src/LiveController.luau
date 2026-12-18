local Players=game:GetService("Players")
local R=game:GetService("ReplicatedStorage")
local F=require(R.Packages.Fusion)
local C=require(R.Shared.Components)
local world=require(R.Shared.ecs.world)
local Packs=require(R.Shared.combat.Packs)
local Network=require(R.Network)
local Controller={}
local function ownedPack()
    for id, player in world:query(C.Player) do
        if player == Players.LocalPlayer then return Packs.ownedPack(id) end
    end
end

function Controller.new(state,settings,Progression,Loot,Runs,emit)
    local self={busy=false,message="Ready",nextAt=0,completed={},failures={},connections={}}
    self.runs=Runs.new(state,settings,emit)
    function self:destroy() self.runs:destroy() end
    function self:collectDrops() Loot.magnet(settings.values) end
    function self:teamHealth()
        local pack=ownedPack()
        if not pack then return nil end
        local health,maximum=0,0
        for _,member in ipairs(Packs.members(pack)) do
            local hp, max = world:get(member,C.CurrentHealth), world:get(member,C.MaxHealth)
            if hp and max and max > 0 then
                health+=hp
                maximum+=max
            end
        end
        return maximum>0 and health/maximum*100 or nil
    end
    function self:teamNear(position)
        local pack = ownedPack()
        if not pack then return false end
        local alive = 0
        for _, member in ipairs(Packs.members(pack)) do
            if (world:get(member, C.CurrentHealth) or 1) > 0 then
                local memberPosition = world:get(member, C.Position)
                if typeof(memberPosition) ~= "Vector3" or (memberPosition - position).Magnitude > 24 then return false end
                alive += 1
            end
        end
        return alive > 0
    end
    function self:reset()
        table.clear(self.failures)
        self.nextAt=0
    end
    function self:tick(now,maximumRank)
        if state.destroyed or self.busy or now<self.nextAt then return end
        local values=settings.values
        local plans=Loot.plans(values)
        local run=self.runs:plan()
        if run then table.insert(plans,run) end
        local progression,reason=Progression.plan(values)
        if progression then progression.activity="Champions"; table.insert(plans,progression) end
        table.sort(plans,function(a,b)
            return (table.find(values.priority,a.activity) or 99)<(table.find(values.priority,b.activity) or 99)
        end)
        local selected
        for _,plan in ipairs(plans) do
            local record=self.failures[plan.key or plan.label]
            local rank=table.find(values.priority,plan.activity) or 99
            local allowed=plan.activity=="Defense" or plan.activity=="Champions" or rank<=(maximumRank or math.huge)
            if allowed and not (plan.key and self.completed[plan.key]) and not (record and (record.attempts>=3 or now<record.retryAt)) then selected=plan; break end
        end
        if not selected then
            self.message=self.runs.message or reason or "No eligible actions"
            if values.reroll and reason then self.traitMessage = reason end
            self.nextAt=now+1
            return
        end
        self.busy=true
        self.message=selected.label
        if selected.flag == "reroll" then self.traitMessage = selected.label end
        self.startedAt=now
        task.spawn(function()
            local ok,success,message,needsReview=pcall(function()
                if state.destroyed or not settings.values[selected.flag] then return false,"Cancelled" end
                if selected.position then
                    local character=Players.LocalPlayer.Character
                    if not character then return false,"Waiting for character" end
                    Network.RetreatUnits:FireServer()
                    local destination=selected.position+Vector3.new(0,3,5)
                    character:PivotTo(CFrame.lookAt(destination,selected.position))
                    task.wait(0.3)
                end
                if state.destroyed or not settings.values[selected.flag] then return false,"Cancelled" end
                local function execute()
                    if state.destroyed or not settings.values[selected.flag] then return false,"Cancelled" end
                    return selected.run(function()
                        if not state.destroyed then return settings.values end
                    end, function(message)
                        self.traitMessage = message
                    end, function()
                        state.setOption("questFeed", false)
                    end)
                end
                if selected.activity == "Chests" then
                    return state.withSlot(values.chestTeamSlot,true,execute)
                elseif selected.flag == "raids" and (selected.label == "Select raid" or selected.label == "Ready for run") then
                    return state.withSlot(values.raidTeamSlot,false,execute)
                end
                return execute()
            end)
            if state.destroyed then return end
            self.busy=false
            if selected.flag == "reroll" and (not ok or needsReview) then
                state.setOption("reroll", false)
                self.traitMessage = ok and message or "Roll response unconfirmed, check the trait before retrying"
            elseif selected.flag == "reroll" then
                if success and (message == "Desired trait reached" or message == "Out of trait tokens") then
                    state.setOption("reroll", false)
                end
                self.traitMessage = success and message or "Server rejected the roll"
            end
            self.nextAt=os.clock()+(ok and success and (selected.successDelay or 2) or 5)
            if ok and success then
                if selected.key then self.completed[selected.key]=true end
                self.message=selected.label.." · completed"
            else
                local key=selected.key or selected.label
                local record=self.failures[key] or {attempts=0}
                record.attempts+=1
                record.retryAt=self.nextAt
                self.failures[key]=record
                self.message=selected.label.." · "..tostring(ok and message or success)
            end
        end)
    end
    return self
end
return Controller
