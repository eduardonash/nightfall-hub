local R=game:GetService("ReplicatedStorage")
local world=require(R.Shared.ecs.world)
local C=require(R.Shared.Components)
local Packs=require(R.Shared.combat.Packs)
local Focus=require(R.Client.HostileFocus)
local Guard={}
function Guard.new()
    local previous={}
    local breaks={}
    local nextSample=0
    local self={}
    function self:update(now)
        if now<nextSample then return end
        nextSample=now+0.1
        local engaged=Focus.resolve()
        local active={}
        for pack in pairs(engaged and engaged.packSet or {}) do
            for _,member in ipairs(Packs.activeMembers(pack)) do
                active[member]=true
                local current=world:get(member,C.CurrentGuard)
                if world:has(member,C.GuardBroken) or type(current)=="number" and current<=0 and previous[member] and previous[member]>0 then
                    breaks[pack]=now+1
                end
                previous[member]=current
            end
        end
        for member in pairs(previous) do if not active[member] then previous[member]=nil end end
        for pack,untilTime in pairs(breaks) do if untilTime<now then breaks[pack]=nil end end
    end
    function self:canUse(pack,now)
        if breaks[pack] and breaks[pack]>=now then return true end
        local guarded=false
        for _,member in ipairs(Packs.activeMembers(pack)) do
            local maximum=world:get(member,C.MaxGuard) or 0
            local current=world:get(member,C.CurrentGuard)
            if maximum>0 or type(current)=="number" and current>0 then guarded=true end
            if world:has(member,C.GuardBroken) or maximum>0 and type(current)=="number" and current<=0 then return true end
        end
        return not guarded
    end
    return self
end
return Guard
