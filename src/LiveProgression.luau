local R = game:GetService("ReplicatedStorage")
local Fusion = require(R.Packages.Fusion)
local Data = require(R.Client.services.ClientDataService).Fusion
local Network = require(R.Network)
local Rules = require(R.Shared.ChampionRules)
local Evolve = require(R.Shared.EvolveRules)
local Traits = require(R.Shared.TraitDefs)
local Characters = require(R.Shared.CharacterDefs)
local Feed = require(R.Config.ChampionFeedConfig)
local Caps = require(R.Shared.ChampionLevelCap)
local Storage = require(R.Config.ChampionStorageConfig)
local Merchant = require(R.Config.MerchantCatalog)
local UIGlobals = require(R.Client.services.ClientUIService.UIGlobals)
local Quests=require(R.Config.Quests)
local QuestLogic=require(R.Shared.QuestLogic)
local QuestContext=require(R.Client.services.ClientQuestContext)
local Items=require(R.Shared.ItemDefs)
local Progression = {}
local Lineup=bundled.LiveLineup()
local function read(key) return Fusion.peek(Data[key]) end
local function request(remote, ...)
    local result = remote:InvokeServer(...)
    if type(result)=="table" then return result.success==true,result.reason end
    return result==true,"Request was refused"
end
function Progression.plan(v)
    if Fusion.peek(UIGlobals.TeamChangeBlock) then return nil,Fusion.peek(UIGlobals.TeamChangeBlock) end
    local champions = read("Champions") or {}
    local items = read("Items") or {}
    local equipped = read("EquippedChampions") or {}
    local function isEquipped(uid) return table.find(equipped,uid)~=nil end
    local minorFeed=false
    if v.questTasks then
        local context=Fusion.peek(QuestContext)
        for questId,progress in pairs(context.questProgress) do
            if QuestLogic.getQuestState(questId,context)=="in_progress" then
                for index,objective in ipairs(Quests.getQuest(questId).objectives) do
                    if not QuestLogic.evaluateObjective(objective,context,QuestLogic.countOf(progress,index)).met then
                        if objective.kind=="event" and (objective.event=="champion_fed" or objective.event=="champion_level") then minorFeed=true end
                        if objective.kind=="equip" then
                            for uid,champion in pairs(champions) do
                                local definition=Characters.get(champion.id)
                                if not isEquipped(uid) and (not objective.element or definition.element==objective.element) and (not objective.shiny or champion.shiny) then
                                    local team=Lineup.forQuest(champions,equipped,uid,read("EquipSlots") or 1,Rules)
                                    if team then
                                        return {flag="questTasks",label="Equip quest champion",run=function() Network.SetEquippedChampions:FireServer(team); return true end}
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if v.reroll then
        local champion = champions[v.traitChampion]
        local slot = v.traitSlot
        if champion and Traits.isSlotUnlocked(champion,slot) then
            local current = (champion.traits or {})[slot]
            if table.find(v.stopTraits,current) then return nil,"Desired trait reached" end
            if (items[Traits.REROLL_CURRENCY] or 0)>=Traits.REROLL_COST then
                return {flag="reroll",label="Reroll trait",run=function() return request(Network.RerollChampionTrait,v.traitChampion,slot) end}
            end
        end
    end
    for uid,champion in pairs(champions) do
        if v.ascend and (v.ascendMythic or Characters.get(champion.id).rarity~="Mythic") then
            local copies = Rules.autoFill(champions,uid,isEquipped)
            if Rules.planStarUp(champions,uid,copies,isEquipped) then
                return {flag="ascend",label="Ascend champion",run=function() return request(Network.FuseChampion,uid,copies) end}
            end
        end
        if v.evolve and Evolve.plan(champions,items,uid) then
            return {flag="evolve",label="Evolve champion",run=function() return request(Network.EvolveChampion,uid) end}
        end
        local feeding = v.feed and (not v.equippedOnly or isEquipped(uid)) and (#v.levelChampions>0 and table.find(v.levelChampions,uid) or #v.levelChampions==0 and isEquipped(uid)) or minorFeed and isEquipped(uid)
        if feeding then
            local fruits=v.fruits
            if minorFeed and #fruits==0 then
                fruits={}
                for item,count in pairs(items) do if count>0 and Items.isFeedable(item) then table.insert(fruits,item) end end
                table.sort(fruits)
            end
            for _,fruit in ipairs(fruits) do
                if (items[fruit] or 0)>0 then
                    local selected={[fruit]=1}
                    local preview=Feed.resolve(champion,selected,Caps.hardForCleared(read("ClearedBosses")))
                    if preview.xpGranted>0 then
                        return {flag=minorFeed and "questTasks" or "feed",label="Feed champion",run=function() return request(Network.FeedChampion,uid,selected) end}
                    end
                elseif v.feed and v.buyFruit then
                    local merchant=Merchant.get("GoldMerchant")
                    for index,offer in ipairs(merchant.offers) do
                        if offer.itemId==fruit and Merchant.isOfferUnlocked(offer,read("ClearedBosses")) and (items.gold or 0)-offer.price>=(tonumber(v.keepGold) or 0) then
                            return {flag="buyFruit",label="Buy feeding fruit",run=function() return request(Network.PurchaseMerchantOffer,"GoldMerchant",index,Merchant.getPackSize(offer)) end}
                        end
                    end
                end
            end
        end
    end
    if v.dismantle and (not v.onlyFull or Storage.room(champions,read("ChampionStorageCapacity"))<=0) then
        local selected={}
        for uid,champion in pairs(champions) do
            if table.find(v.dismantleRarities,Characters.get(champion.id).rarity) and not Rules.consumeBlock(champion,isEquipped(uid)) and (not v.keepAscended or (champion.stars or 0)==0) then
                table.insert(selected,uid)
            end
        end
        if #selected>0 then return {flag="dismantle",label="Dismantle selected rarities",run=function() return request(Network.DismantleChampions,selected) end} end
    end
    return nil,"No eligible champion actions"
end
return Progression
