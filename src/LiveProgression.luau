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
local Policy=bundled.QuestPolicy()
local Localize=require(R.Packages.Localize)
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
    if v.questTasks and (v.questEquip or v.questFeed) then
        local context=Fusion.peek(QuestContext)
        for questId,progress in pairs(context.questProgress) do
            if QuestLogic.getQuestState(questId,context)=="in_progress" then
                for index,objective in ipairs(Quests.getQuest(questId).objectives) do
                    if not QuestLogic.evaluateObjective(objective,context,QuestLogic.countOf(progress,index)).met then
                        if objective.kind=="event" and (objective.event=="champion_fed" or objective.event=="champion_level") then minorFeed=true end
                        if objective.kind=="equip" and Policy.canEquip(v) then
                            for uid,champion in pairs(champions) do
                                local definition=Characters.get(champion.id)
                                if not isEquipped(uid) and (not objective.element or definition.element==objective.element) and (not objective.shiny or champion.shiny) then
                                    local team=Lineup.forQuest(champions,equipped,uid,read("EquipSlots") or 1,Rules)
                                    if team then
                                        return {flag="questTasks",label="Equip quest champion",run=function(current)
                                            if not Policy.canEquip(current()) then return false,"Cancelled" end
                                            Network.SetEquippedChampions:FireServer(team)
                                            return true
                                        end}
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    local uid = v.questChampion
    if minorFeed and v.questFeed and champions[uid] then
        for _,fruit in ipairs(v.questFruits or {}) do
            if Policy.canFeed(v,uid,equipped,fruit) and (items[fruit] or 0)>0 then
                local selected = {[fruit]=1}
                if Feed.resolve(champions[uid],selected,Caps.hardForCleared(read("ClearedBosses"))).xpGranted>0 then
                    return {flag="questFeed",label="Quest feed: "..fruit,run=function(current,_,disarm)
                        return Policy.feedOnce(current(),uid,read("EquippedChampions") or {},fruit,disarm,function(id,fruitItems)
                            return request(Network.FeedChampion,id,fruitItems)
                        end)
                    end}
                end
            end
        end
    end
    if v.reroll then
        if #v.stopTraits == 0 then return nil, "Select a trait to stop on" end
        local uid = v.traitChampion
        local champion = champions[uid]
        local slot = v.traitSlot
        if champion and Traits.isSlotUnlocked(champion,slot) then
            local current = (champion.traits or {})[slot]
            if table.find(v.stopTraits,current) then return nil,"Desired trait reached" end
            if (items[Traits.REROLL_CURRENCY] or 0)>=Traits.REROLL_COST then
                return {flag = "reroll", label = "Rerolling trait", successDelay = 0, run = function(currentSettings, updateStatus)
                    local rateLimitFloor, nextRollAt, consecutiveLimits = 0, 0, 0
                    while true do
                        local delay = nextRollAt - os.clock()
                        if delay > 0 then task.wait(delay) end
                        local currentValues = currentSettings()
                        if not currentValues or not currentValues.reroll or currentValues.traitChampion ~= uid
                            or currentValues.traitSlot ~= slot or #currentValues.stopTraits == 0 then
                            return true, "Reroll stopped"
                        end
                        local balance = (read("Items") or {})[Traits.REROLL_CURRENCY] or 0
                        local before = (read("Champions") or {})[uid]
                        if not before or not Traits.isSlotUnlocked(before, slot) or Fusion.peek(UIGlobals.TeamChangeBlock) then
                            return false, "Champion or trait slot is unavailable"
                        end
                        local oldTrait = (before.traits or {})[slot]
                        if table.find(currentValues.stopTraits, oldTrait) then return true, "Desired trait reached" end
                        if balance < Traits.REROLL_COST then return true, "Out of trait tokens" end

                        updateStatus("Rerolling trait")
                        local result = Network.RerollChampionTrait:InvokeServer(uid, slot)
                        nextRollAt = os.clock() + math.max(currentValues.rerollDelay, rateLimitFloor)
                        if type(result) ~= "table" or result.success ~= true then
                            local reason = type(result) == "table" and result.reason or nil
                            local template = type(reason) == "table" and reason.template or reason
                            if type(template) == "string" and template:lower():match("^%s*slow down[%p%s]*$") then
                                consecutiveLimits += 1
                                if consecutiveLimits >= 3 then
                                    return false, "Game is still rate limiting rolls. Auto Reroll paused.", true
                                end
                                local backoff = 2 ^ consecutiveLimits
                                rateLimitFloor = math.max(rateLimitFloor, backoff)
                                local wait = math.max(currentValues.rerollDelay, rateLimitFloor)
                                nextRollAt = os.clock() + wait
                                updateStatus(string.format("Game rate limit. Waiting %gs", wait))
                                continue
                            end
                            if type(reason) == "table" then reason = Localize.PlayerText.show(reason) end
                            return false, type(reason) == "string" and reason or "Server rejected the roll", true
                        end
                        consecutiveLimits = 0
                        local rolled = result.traitId
                        if type(rolled) ~= "string" or rolled == "" then
                            return false, "Server did not report the rolled trait", true
                        end
                        local latest = currentSettings()
                        if not latest or not latest.reroll or latest.traitChampion ~= uid or latest.traitSlot ~= slot then
                            return true, "Reroll stopped"
                        end
                        if table.find(latest.stopTraits, rolled) then return true, "Desired trait reached" end

                        local deadline = os.clock() + 6
                        local confirmed = false
                        repeat
                            local updated = (read("Champions") or {})[uid]
                            local tokens = (read("Items") or {})[Traits.REROLL_CURRENCY] or 0
                            -- An identical trait does not require a replacement champion record.
                            if updated and (updated.traits or {})[slot] == rolled and tokens <= balance - Traits.REROLL_COST then
                                confirmed = true
                                break
                            end
                            task.wait(0.05)
                        until os.clock() >= deadline
                        if not confirmed then return false, "Roll accepted, but the trait or token balance did not sync", true end
                    end
                end}
            end
            return nil, "Out of trait tokens"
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
        local feeding = v.feed and (not v.equippedOnly or isEquipped(uid)) and (#v.levelChampions>0 and table.find(v.levelChampions,uid) or #v.levelChampions==0 and isEquipped(uid))
        if feeding then
            for _,fruit in ipairs(v.fruits) do
                if (items[fruit] or 0)>0 then
                    local selected={[fruit]=1}
                    local preview=Feed.resolve(champion,selected,Caps.hardForCleared(read("ClearedBosses")))
                    if preview.xpGranted>0 then
                        return {flag="feed",label="Feed champion",run=function() return request(Network.FeedChampion,uid,selected) end}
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
