-- Verified against Anime Champions X client services through Roblox MCP.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Fusion = require(ReplicatedStorage.Packages.Fusion)
local Quests = require(ReplicatedStorage.Config.Quests)
local QuestLogic = require(ReplicatedStorage.Shared.QuestLogic)
local MilestoneLogic = require(ReplicatedStorage.Shared.MilestoneLogic)
local Npcs = require(ReplicatedStorage.Config.Npcs)
local NpcModels = require(ReplicatedStorage.Client.npc.NpcModels)
local QuestContext = require(ReplicatedStorage.Client.services.ClientQuestContext)
local Data = require(ReplicatedStorage.Client.services.ClientDataService).Fusion
local SeasonPass = require(ReplicatedStorage.Client.services.ClientSeasonPassService)
local ChampionRanking = require(ReplicatedStorage.Shared.ChampionRanking)
local UIGlobals = require(ReplicatedStorage.Client.services.ClientUIService.UIGlobals)
local Network = require(ReplicatedStorage.Network)
local IndexRewards=require(ReplicatedStorage.Client.services.ClientIndexRewards)
local Rewards = {}

function Rewards.new(state, settings)
    local self = { busy = false, moving = false, message = "Checking quests and rewards", claimed = {}, failures = {}, records = {}, nextCheck = 0 }
    local player = Players.LocalPlayer
    local function read(field)
        return Data[field] and Fusion.peek(Data[field]) or {}
    end
    local function npcAvailable(id)
        if Fusion.peek(UIGlobals.GamemodeId)~="overworld" then return nil end
        local definition = Npcs.get(id)
        return definition and definition.overworldWorldId == player:GetAttribute("OverworldWorldId") and NpcModels.shown(id)
    end
    local function operation(key, flag, label, invoke, npc)
        if not settings.values[flag] then return nil end
        local record = self.records[key]
        if record and (record.done or record.attempts >= 3 or os.clock() < record.retryAt) then return nil end
        if npc and not npcAvailable(npc) then return nil end
        return { key = key, flag = flag, label = label, invoke = invoke, npc = npc }
    end
    local function selectAction()
        local context = Fusion.peek(QuestContext)
        for _, line in pairs(Quests.getAllLines()) do
            for _, id in ipairs(line.quests) do
                if QuestLogic.getQuestState(id, context) == "claimable" then
                    local npc = QuestLogic.handInNpc(id, context)
                    local action = operation("claim/" .. id, "claim", "Turn in " .. Quests.getQuest(id).displayName, function()
                        if QuestLogic.getQuestState(id, Fusion.peek(QuestContext)) ~= "claimable" then return true end
                        return Network.ClaimQuest:InvokeServer(id)
                    end, npc)
                    if action then return action end
                end
            end
        end
        if QuestLogic.getDailyBonusProgress(context).state == "claimable" then
            local action = operation("daily/" .. tostring(Quests.dailyCurrentDay()), "daily", "Claim daily bonus", function()
                return Network.ClaimDailyBonus:InvokeServer()
            end)
            if action then return action end
        end
        if settings.values.discoveries then
            local index=Fusion.peek(IndexRewards)
            if index and index.count>0 then
                local keys=table.clone(index.discoveries.ids)
                for _,tier in ipairs(index.tiers)do table.insert(keys,tostring(tier.trackId).."/"..tostring(tier.tier))end
                table.sort(keys)
                local action=operation("index/"..table.concat(keys,","),"discoveries","Claim index rewards",function()
                    if Fusion.peek(IndexRewards).count<=0 then return true end
                    return Network.ClaimAllDiscoveries:InvokeServer()
                end)
                if action then return action end
            end
        end
        local milestoneContext = { stats = read("Stats"), discoveredCharacters = read("DiscoveredCharacters"), claimedMilestones = read("ClaimedMilestones") }
        for _, tier in ipairs(MilestoneLogic.allReadyTiers(milestoneContext)) do
            local action = operation("milestone/" .. tier.trackId .. "/" .. tier.tier, "milestones", "Claim milestone " .. tier.name, function()
                return Network.ClaimMilestone:InvokeServer(tier.trackId)
            end)
            if action then return action end
        end
        local pass = SeasonPass.Progress and Fusion.peek(SeasonPass.Progress)
        if pass then
            for tier = 1, pass.tier do
                if not pass.claimed.free[tier] then
                    local action = operation("pass/free/" .. tier, "pass", "Claim Champion Pass tier " .. tier, function()
                        return Network.ClaimSeasonPassReward:InvokeServer(tier, "free")
                    end)
                    if action then return action end
                end
            end
        end
        local purchased = read("PurchasedPacks")
        for key, eligible in pairs(read("FreeClaims")) do
            if eligible == true and not purchased[key] then
                local action = operation("free/" .. key, "freeRewards", "Claim free reward " .. key, function()
                    return Network.ClaimFreeProduct:InvokeServer(key)
                end)
                if action then return action end
            end
        end
        if settings.values.accept then
            for _, line in pairs(Quests.getAllLines()) do
                for _, id in ipairs(line.quests) do
                    local offer = QuestLogic.getOffer(id, context)
                    if offer and offer.available and QuestLogic.npcPresent(offer.npcId, context) then
                        local action = operation("accept/" .. id, "accept", "Accept " .. Quests.getQuest(id).displayName, function()
                            if not Fusion.peek(QuestContext).metGivers[offer.npcId] then
                                Network.MeetNpc:FireServer(offer.npcId)
                            end
                            if QuestLogic.metBeforeAccept(id, Fusion.peek(QuestContext)) then
                                return Network.ClaimNpcOffer:InvokeServer(offer.npcId, id)
                            end
                            return Network.AcceptNpcQuest:InvokeServer(offer.npcId, id)
                        end, offer.npcId)
                        if action then return action end
                    end
                end
            end
        end
        local v = settings.values
        local savedTeamActive = v.raids and (v.raidTeamSlot or 0)>0 or v.summon and (v.summonTeamSlot or 0)>0
        if v.equip and not savedTeamActive and not Fusion.peek(UIGlobals.TeamChangeBlock) then
            local current = read("EquippedChampions")
            local best = ChampionRanking.pickBest(read("Champions"), Fusion.peek(Data.EquipSlots), current)
            if table.concat(current, ",") ~= table.concat(best, ",") then
                return operation("equip/" .. table.concat(best, ",") .. "/from/" .. table.concat(current, ","), "equip", "Equip best team", function()
                    Network.SetEquippedChampions:FireServer(best)
                    task.wait(1)
                    return table.concat(read("EquippedChampions"), ",") == table.concat(best, ","), "Team change was not confirmed"
                end)
            end
        end
    end
    function self:questTargets()
        local context = Fusion.peek(QuestContext)
        local targets = {}
        for id, progress in pairs(context.questProgress) do
            if QuestLogic.getQuestState(id, context) == "in_progress" then
                local definition = Quests.getQuest(id)
                for index, objective in ipairs(definition.objectives) do
                    if (objective.kind == "kill" or objective.kind=="collect") and (QuestLogic.countOf(progress, index) or 0) < objective.target then
                        targets[objective.enemyId or "*"] = true
                    elseif objective.kind=="event" and (QuestLogic.countOf(progress,index) or 0)<objective.target and (objective.event=="glistening_kill" or objective.event=="basic_attack_kill" or objective.event=="ability_cast" or objective.event=="super_effective_hit" or objective.event=="auto_attack_kill") then
                        targets["*"]=true
                    end
                end
            end
        end
        return targets
    end
    function self:tick(now)
        if state.destroyed then return end
        if self.busy then
            if now - self.startedAt > 15 then self.message = "Waiting for server response · " .. self.currentLabel end
            return
        end
        if now < self.nextCheck then return end
        self.nextCheck = now + 1
        local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.Health <= 0 then self.message = "Waiting for respawn"; return end
        local action = selectAction()
        if not action then
            self.message = next(self.failures) and "Some requests failed. Toggle that feature to retry." or "No eligible quests or rewards"
            return
        end
        self.busy, self.moving = true, action.npc ~= nil
        self.startedAt, self.currentLabel = now, action.label
        self.message = action.label
        task.spawn(function()
            local ok, success, reason = pcall(function()
                if action.npc then
                    local model = npcAvailable(action.npc)
                    if not model then return false, "NPC is unavailable in the current world" end
                    local destination = model:GetPivot().Position + Vector3.new(0, 2, 7)
                    player.Character:PivotTo(CFrame.lookAt(destination, model:GetPivot().Position))
                    task.wait(0.35)
                end
                if state.destroyed or not settings.values[action.flag] then return false, "Cancelled" end
                return action.invoke()
            end)
            if state.destroyed then return end
            self.busy, self.moving = false, false
            if reason == "Cancelled" then self.message = "Cancelled"; return end
            local previous = self.records[action.key]
            local attempts = (previous and previous.attempts or 0) + 1
            self.records[action.key] = { done = ok and success == true, attempts = attempts, retryAt = os.clock() + 5 * attempts }
            if ok and success == true then
                self.claimed[action.key] = true
                self.failures[action.key] = nil
                self.message = action.label .. " · completed"
            else
                self.failures[action.key] = ok and tostring(reason or "Server rejected request") or tostring(success)
                self.message = action.label .. " · " .. self.failures[action.key]
            end
        end)
    end
    function self:reset()
        for key, record in pairs(self.records) do if not record.done then self.records[key] = nil end end
        table.clear(self.failures)
        self.nextCheck = 0
    end
    return self
end
return Rewards
