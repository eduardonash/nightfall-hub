local R=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local Fusion=require(R.Packages.Fusion)
local Context=require(R.Client.services.ClientQuestContext)
local QuestLogic=require(R.Shared.QuestLogic)
local QuestItems=require(R.Config.QuestItems)
local Chest=require(R.Shared.ChestClaimants)
local Network=require(R.Network)
local world=require(R.Shared.ecs.world)
local C=require(R.Shared.Components)
local Data=require(R.Client.services.ClientDataService).Fusion
local Policy=bundled.QuestPolicy()
local Loot={}
local magnetized={}
function Loot.magnet(v)
    if not v.drops then return end
    local character=Players.LocalPlayer.Character
    if not character then return end
    local destination=character:GetPivot().Position+Vector3.new(0,1,0)
    local visible={}
    for entity,position,drop in world:query(C.Position,C.DropInfo):with(C.Drop) do
        if drop.id then visible[drop.id]=true end
        if drop.id and not magnetized[drop.id] and drop.state=="idle" and (drop.pickupAt or 0)<=os.clock() and (position-destination).Magnitude<=100 then
            local updated=table.clone(drop)
            updated.state="windup"
            updated.phaseStartedAt=os.clock()
            updated.windupStartPos=destination
            updated.bounceStartedAt=nil
            world:set(entity,C.Position,destination)
            world:set(entity,C.DropInfo,updated)
            magnetized[drop.id]=true
        end
    end
    for id in pairs(magnetized) do if not visible[id] then magnetized[id]=nil end end
end
function Loot.plans(v)
    local plans={}
    local player=Players.LocalPlayer
    local character=player.Character
    if not character then return plans end
    local origin=character:GetPivot().Position
    if v.questItems or Policy.collect(v) then
        local context=Fusion.peek(Context)
        for _,model in ipairs(workspace:QueryDescendants("Model[$" .. QuestItems.ID_ATTRIBUTE .. "]")) do
            local id=model:GetAttribute(QuestItems.ID_ATTRIBUTE)
            local reach=v.questItems and 1000 or 100
            if (model:GetPivot().Position-origin).Magnitude<reach then
                for _,quest in ipairs(QuestLogic.questsFinding(id)) do
                    if QuestLogic.getQuestState(quest,context)=="in_progress" and not QuestLogic.spotFound(quest,id,context) then
                        table.insert(plans,{activity="Quest Items",flag=v.questItems and "questItems" or "questTasks",label="Collect quest item",position=model:GetPivot().Position,run=function(current)
                            local latest=current()
                            if not latest or not (latest.questItems or Policy.collect(latest)) then return false,"Cancelled" end
                            return Network.FindQuestItem:InvokeServer(quest)
                        end})
                        break
                    end
                end
            end
        end
    end
    if v.chests or v.raidChests then
        local items=Fusion.peek(Data.Items) or {}
        for _,model in ipairs(workspace:QueryDescendants("Model.Chest, BasePart.Chest")) do
            local id=model:GetAttribute("ChestId")
            local key=model:GetAttribute(Chest.KEY_ATTRIBUTE)
            local free=Chest.mayClaim(model:GetAttribute(Chest.FREE_ATTRIBUTE),player.UserId) and model:GetAttribute(Chest.FREE_ATTRIBUTE)~=nil
            if id and Chest.mayClaim(model:GetAttribute(Chest.ATTRIBUTE),player.UserId) and (not key or free or v.useKeys and (items[key] or 0)>0) and (model:GetPivot().Position-origin).Magnitude<1000 then
                table.insert(plans,{activity="Chests",flag=v.chests and "chests" or "raidChests",key="chest/"..tostring(id),label="Open chest",position=model:GetPivot().Position,run=function()
                    Network.OpenChest:FireServer(id)
                    task.wait(2)
                    return not model:IsDescendantOf(workspace),"Waiting for chest confirmation"
                end})
            end
        end
    end
    return plans
end
return Loot
