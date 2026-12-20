-- Bundled by build-live.ps1. Auto Farm directly controls execution.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local environment = getgenv()
while not game:IsLoaded() do task.wait(0.2) end
local placeConfig=require(ReplicatedStorage.Config.PlaceConfig)
assert(placeConfig.isProductionUniverse() or placeConfig.isPlaytestUniverse(), "This hub targets Anime Champions X and its subplaces")
local fusion=require(ReplicatedStorage.Packages.Fusion)
local dataService=require(ReplicatedStorage.Client.services.ClientDataService)
local dataDeadline=os.clock()+30
while fusion.peek(dataService.Status)~="ready" and os.clock()<dataDeadline do task.wait(0.2) end
assert(fusion.peek(dataService.Status)=="ready", "Waiting for player data timed out. Re-execute after the game finishes loading.")
if environment.NightfallRunner and environment.NightfallRunner.stop then environment.NightfallRunner.stop("Replaced by the hub") end
if environment.AnimeChampionsDashboard and environment.AnimeChampionsDashboard.unload then environment.AnimeChampionsDashboard.unload() end
local ui = bundled.VibeUI()
local Pages = bundled.Pages()
local Targeting=bundled.LiveTargeting()
local ZoneQueue=bundled.LiveZones()
local zones=ZoneQueue.new()
for _,page in ipairs(Pages) do
    if page.name=="Farm" then
        for _,section in ipairs(page.sections) do
            if section[1]=="Auto Farm" then
                for index=#section[3],1,-1 do
                    if section[3][index].id=="nearest" then table.remove(section[3],index) end
                end
                table.insert(section[3],3,{id="targetingMode",name="Targeting Mode",kind="Dropdown",catalog="targetingModes",default="nearest",info="Choose the next enemy group by remaining HP, level, or distance. Bigger Groups First ranks by living group size before other preferences in the overworld. Finish the current target before switching."})
                table.insert(section[3],4,{id="enemyCategory",name="Enemy Category",kind="Dropdown",catalog="enemyCategories",default="regular",info="Regular Only excludes objective objects, boss-class enemies and champion-rank or higher enemies. Applies to overworld farming. Required mission and raid enemies remain eligible."})
                for _,field in ipairs(section[3]) do
                    if field.id=="targets" then field.info="Select enemies to travel to their unlocked world. Leave empty to farm the current world. Zone Queue and newest-world travel take precedence." end
                end
            end
        end
    end
    if page.name=="Champions" then
        for _,section in ipairs(page.sections) do
            if section[1]=="Leveling" then
                table.insert(section[3],1,{id="equippedOnly",name="Equipped Only",kind="Toggle",default=true,info="Limit the leveling list and feeding to equipped champions."})
                for _,field in ipairs(section[3]) do if field.id=="levelChampions" then field.catalog="feedChampions" end end
            end
        end
        table.insert(page.sections,{"Champion Details",1,{
            {id="inspectChampion",name="Champion",kind="Dropdown",catalog="champions",default=""},
            {id="inspect",name="Show Unit Details",kind="Button"},
        }})
    end
end
local Settings = bundled.Settings()
local OrderList = bundled.OrderList()
local LiveGame = bundled.LiveGame()
local player = Players.LocalPlayer
local world = require(ReplicatedStorage.Shared.ecs.world)
local components = require(ReplicatedStorage.Shared.Components)
local packs = require(ReplicatedStorage.Shared.combat.Packs)
local Overworld = require(ReplicatedStorage.Config.OverworldMode)
local teams = require(ReplicatedStorage.Shared.utils.TeamUtils)
local characterDefs=require(ReplicatedStorage.Shared.CharacterDefs)
local replicator = require(ReplicatedStorage.Client.replicator)
local focus = require(ReplicatedStorage.Client.HostileFocus)
local network = require(ReplicatedStorage.Network)
local abilities = require(ReplicatedStorage.Client.services.ClientChampionAbilityService)
local roster=require(ReplicatedStorage.Client.services.ClientRosterService)
local guard=bundled.LiveGuard().new()
local globals=require(ReplicatedStorage.Client.services.ClientUIService.UIGlobals)
local transition=require(ReplicatedStorage.Client.services.ClientTeleportTransitionService)
local range = require(ReplicatedStorage.Config.CombatConfig).ATTACK_ORDER.MAX_DISTANCE
local state = { version="1.7.35", running = false, destroyed = false, active = nil, error = nil, attempts = 0, enemiesLeft = 0 }
environment.AnimeChampionsDashboard = state
local engineSettings = settings
local settings = Settings.new(Pages)
settings.fields.shopQuantity.max = LiveGame.shopQuantityLimit
local gameActions = LiveGame.new(state, settings)
local transactionFlags={"defense","summon","unlockBanners","buy","repair","newest","ascend","evolve","reroll","feed","buyFruit","dismantle","missions","raids","boss","questTasks","questFeed","questEquip","chests","raidChests","questItems","christmasGifts","drops"}
local catalogs, controls, orders = {}, {}, {}
local enemySelections={}
local enemyWorlds = {}
local nextFarmTravel = 0
local giftState, giftConfig
local function giftDestination(current)
    if not current or not settings.values.christmasGifts then return nil end
    if not giftState then
        local service = ReplicatedStorage.Client.services:FindFirstChild("ClientChristmasGiftState")
        local config = ReplicatedStorage.Config:FindFirstChild("ChristmasGifts")
        if not service or not config then return nil end
        giftConfig = require(config)
        giftState = require(service)
    end
    return Targeting.giftWorld(fusion.peek(giftState.Standing),Overworld,LiveGame.read("ClearedBosses"),current)
end
local target, targetSince, teamWaitUntil
for _, page in ipairs(Pages) do
    for _, section in ipairs(page.sections) do
        for _, field in ipairs(section[3]) do
            if field.catalog then catalogs[field.catalog] = {} end
        end
    end
end
catalogs.afterRun = { { id = "world", label = "Back To World" } }
local function enemies()
    local result = {}
    local inInstance = fusion.peek(globals.GamemodeId) ~= "overworld"
    local area = not inInstance and LiveGame.world()
    local giftId = area and giftConfig and giftConfig.CANES_BY_WORLD[area] and giftConfig.characterFor(area)
    local sizeFirst = not inInstance and state.running and settings.values.biggerGroupsFirst
    local requireTargetable = inInstance or state.running and settings.values.zoneQueue
    local entity
    for id, value in world:query(components.Player) do
        if value == player then entity = id break end
    end
    if not entity then return result end
    for id, summary in pairs(packs.activeSummaries()) do
        local member = summary.members[1]
        local inArea=inInstance and world:get(id,components.PackWorld)==nil or not inInstance and world:get(id,components.PackWorld)==area
        if (sizeFirst or inInstance and settings.values.defense) and inArea then
            member=nil
            for _,unit in ipairs(summary.members) do
                local hp=world:get(unit,components.CurrentHealth)
                if (hp==nil or hp>0) and world:has(unit,components.Targetable) and not world:has(unit,components.Sealed)
                    and not world:has(unit,components.OtherWorld) and teams.areEntitiesHostile(entity,unit) then
                    member=unit
                    break
                end
            end
        end
        local available=not requireTargetable or member and world:has(member,components.Targetable) and not world:has(member,components.Sealed) and not world:has(member,components.OtherWorld)
        if member and summary.centroid and inArea and available and teams.areEntitiesHostile(entity, member) then
            local character = world:get(member, components.Character)
            local health,level,remaining=0,0,0
            local special, ranged, santa = false, false, false
            local gift = false
            local selectedMember
            for _,activeMember in ipairs(summary.members) do
                local memberHealth = world:get(activeMember, components.CurrentHealth)
                if sizeFirst and activeMember~=member and (not world:has(activeMember,components.Targetable)
                    or world:has(activeMember,components.Sealed) or world:has(activeMember,components.OtherWorld)
                    or not teams.areEntitiesHostile(entity,activeMember)) then continue end
                health += math.max(0, memberHealth or 0)
                if memberHealth == nil or memberHealth > 0 then remaining += 1 end
                level=math.max(level,world:get(activeMember,components.CharacterLevel) or 0)
                local memberCharacter=world:get(activeMember,components.Character)
                if memberCharacter and (memberHealth == nil or memberHealth > 0) then
                    if not inInstance and not selectedMember and #settings.values.targets > 0
                        and table.find(settings.values.targets, enemySelections[memberCharacter] or memberCharacter) then
                        selectedMember = memberCharacter
                    end
                    if (memberCharacter == giftId or memberCharacter == "christmas_gift") and world:has(activeMember,components.Targetable)
                        and not world:has(activeMember,components.Sealed) and not world:has(activeMember,components.OtherWorld) then
                        gift = true
                    end
                    local def = characterDefs.get(memberCharacter)
                    if Targeting.isSpecial(def,characterDefs.ENEMY_RANK_LADDER.champion.powerRank,world:has(activeMember,components.OverworldBoss)) then special=true end
                    ranged = ranged or def.ranged == true or def.class == "Ranged"
                    local name = tostring(memberCharacter) .. " " .. tostring(def.displayName or "")
                    if name:lower():gsub("[%W_]", ""):find("evilsanta",1,true) then santa = true end
                end
            end
            table.insert(result, {
                id = id, position = summary.centroid,
                character = tostring(character or id),
                selectionId = selectedMember and (enemySelections[selectedMember] or selectedMember) or enemySelections[tostring(character or id)],
                label = world:get(member, components.DisplayName) or tostring(character or id),
                boss=world:has(member,components.BossFight) or world:has(member,components.OverworldBoss),
                special=special,
                ranged=ranged, santa=santa, gift=gift,
                level = level,
                health = health,
                remaining = remaining,
                shiny = world:has(member, components.Shiny),
            })
        end
    end
    return result
end
local syncing = true
local function refresh()
    for name, items in pairs(LiveGame.catalogs(settings.values)) do catalogs[name]=items end
    local maximum,extra=LiveGame.pullCapacity(settings.values.banner)
    settings.fields.pulls.max=maximum
    catalogs.summonCapacity={{id=tostring(maximum),label=tostring(extra)}}
    catalogs.defenseOptions={{id="might",label="Might"},{id="frenzy",label="Frenzy"},{id="finisher",label="Finisher"},
        {id="quickcast",label="Quickcast"},{id="fortitude",label="Fortitude"},{id="reinforcements",label="Reinforcements"}}
    catalogs.targetingModes=Targeting.modes
    catalogs.enemyCategories=Targeting.categories
    local seen, list = {}, {}
    local CharacterDefs = require(ReplicatedStorage.Shared.CharacterDefs)
    local locations = {}
    local cleared = LiveGame.read("ClearedBosses")
    for _, area in ipairs(Overworld.getTravelAreaIds()) do
        if area == Overworld.CITY_ID or not Overworld.isWorldReleased(area) then continue end
        local unlocked = cleared and Overworld.isWorldUnlocked(cleared, area)
        for _, id in ipairs(Overworld.getWorldEnemyIds(area) or {}) do
            if not seen[id] then
                seen[id]=true
                table.insert(list,{id=id,label=CharacterDefs.get(id).displayName})
                locations[id] = {}
            end
            if unlocked then table.insert(locations[id],area) end
        end
    end
    for _, enemy in ipairs(enemies()) do
        if not seen[enemy.character] then
            seen[enemy.character] = true
            table.insert(list, { id = enemy.character, label = enemy.label })
        end
    end
    catalogs.enemies = Targeting.groupEnemies(list)
    enemySelections={}
    enemyWorlds={}
    for _,group in ipairs(catalogs.enemies) do
        local areas = {}
        for _,alias in ipairs(group.aliases) do
            enemySelections[alias]=group.id
            for _, area in ipairs(locations[alias] or {}) do table.insert(areas, area) end
        end
        enemyWorlds[group.id] = areas
    end
end
refresh()
local function cardIds()
    local ids={} for _,item in ipairs(catalogs.cards) do table.insert(ids,item.id) end return ids
end
settings:restore({}, catalogs, cardIds())
for _,id in ipairs(transactionFlags) do settings.values[id]=false end
local rewards = bundled.LiveRewards().new(state, settings)
local webhook = bundled.LiveWebhook().new(state,settings)
local tracker=bundled.LiveStats().new(state,settings,bundled.LiveStatsModel(),webhook)
local eventSequence=0
local function emit(kind,data)
    eventSequence+=1
    webhook:enqueue(kind,data,kind.."/"..eventSequence)
end
local Defense=bundled.Defense()
local defense=Defense.new()
state.defense=defense
local controllers=bundled.LiveController().new(state,settings,bundled.LiveProgression(),bundled.LiveLoot(),bundled.LiveRuns(),emit)
gameActions.emit=emit
ui.Config.Rounded = true
ui.Config.Outlines = true
ui.Config.NotificationSound = ""
ui:SetTheme({ Background = Color3.fromRGB(18,20,23), ["Page Background"] = Color3.fromRGB(18,20,23),
    Inline = Color3.fromRGB(29,31,35), Element = Color3.fromRGB(40,42,47),
    Accent = Color3.fromRGB(255,143,24), Text = Color3.fromRGB(245,245,247),
    Border = Color3.fromRGB(59,63,72), Outline = Color3.fromRGB(76,81,91) })
local input = game:GetService("UserInputService")
if input.TouchEnabled then ui:SetScale(0.85) end
local window = ui:Window({ Title = "Anime Champions X", Layout = "Top", Size = UDim2.fromOffset(750,720), FitToScreen = input.TouchEnabled })
local function notify(message)
    ui:Notification({ Title = "Anime Champions X", Description = message, Type = "warning" })
end
window.Maid:GiveTask(player.Idled:Connect(function()
    if state.destroyed or not settings.values.antiAFK then return end
    local ok = pcall(function()
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        virtualUser:ClickButton2(Vector2.zero)
    end)
    if not ok and not state.antiAFKUnavailable then
        notify("Anti-AFK input is unavailable on this client")
    end
    state.antiAFKUnavailable = not ok
end))
local function stop()
    state.running = false
    state.active = nil
    state.enemiesLeft = 0
    target = nil
    zones:reset()
    settings.values.farm = false
    if controls.farm then
        local previous = syncing
        syncing = true
        controls.farm:Set(false)
        syncing = previous
    end
    network.RetreatUnits:FireServer()
end
local function applyFarmToggle(value)
    if value then
        state.error = nil
        state.attempts = 0
        state.running = true
    else
        stop()
    end
end
local function map(value, items, reverse)
    local lookup = {}
    for _, item in ipairs(items) do
        if reverse then lookup[item.label] = item.id else lookup[item.id] = item.label end
    end
    if type(value) ~= "table" then return lookup[value] end
    local result = {}
    for _, selected in ipairs(value) do
        if lookup[selected] then table.insert(result, lookup[selected]) end
    end
    return result
end
local capacityLabel, updateView
local function sync()
    syncing = true
    if capacityLabel then
        local maximum,extra=LiveGame.pullCapacity(settings.values.banner)
        capacityLabel:SetText(string.format("Summon limit: %d · Extra pulls: %d",maximum,extra))
    end
    for id, control in pairs(controls) do
        local field = settings.fields[id]
        local value = settings.values[id]
        if id=="pulls" then control:SetRange(1,field.max)end
        if field.catalog then
            local labels = {}
            control.ItemTooltips={}
            for _, item in ipairs(catalogs[field.catalog]) do
                table.insert(labels, item.label)
                control.ItemTooltips[item.label]=item.description or item.label
            end
            control:Refresh(labels)
            value = map(value, catalogs[field.catalog])
        end
        control:Set(value)
    end
    local labels={}
    for _,item in ipairs(catalogs.cards) do labels[item.id]=item.label end
    for id, order in pairs(orders) do order:set(settings.values[id], id=="cards" and labels or {}) end
    syncing = false
    if updateView then updateView() end
end
local connected = { summon=true, banner=true, holidayCurrency=true, booster=true, pulls=true, unlockBanners=true, world=true, newest=true,
    repair=true, repairs=true, offers=true, buy=true, keepGold=true,
    accept=true, claim=true, daily=true, milestones=true, pass=true, freeRewards=true, equip=true, questFirst=true,
    farm=true, targets=true, preferred=true, shiny=true, maxLevel=true,
    abilities=true, guardBreak=true, retreat=true, retreatBelow=true, returnAt=true }
for id in pairs(settings.fields) do connected[id]=true end
local actions = {
    refresh = function() refresh(); settings:restore(settings.values, catalogs, cardIds()); sync() end,
    travel = function() local ok,message=gameActions:travel(settings.values.world); if not ok then notify(message) end end,
}
actions.addZone = function()
    local worldId = LiveGame.world()
    if fusion.peek(globals.GamemodeId) ~= "overworld" or not worldId then
        notify("Add zones in the overworld")
        return
    end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then notify("Wait for your character to spawn"); return end
    local number = zones:add(worldId, character, root)
    notify("Added Zone " .. number)
end
actions.clearZones = function()
    zones:clear()
    if settings.values.zoneQueue then target = nil end
    notify("Cleared all zones")
end
actions.refreshTrait=actions.refresh
actions.refreshFeed=actions.refresh
actions.resetStats=function() tracker:reset() end
local webhookInput
local function readWebhookField()
    if webhookInput then webhook:setAddress(webhookInput:GetText()) end
end
actions.sendStats=function()
    readWebhookField()
    tracker:send(true)
    notify(webhook.message)
end
actions.inspect=function()
    local uid=settings.values.inspectChampion
    local champion=(LiveGame.read("Champions") or {})[uid]
    if not champion then notify("Select a champion first"); return end
    local slot=table.find(LiveGame.read("EquippedChampions") or {},uid)
    local name=require(ReplicatedStorage.Shared.CharacterDefs).get(champion.id).displayName
    ui:Prompt({Title="Unit details",Default=name.."\nUnit ID "..uid.."\n"..(slot and "Equipped in slot "..slot or "Unequipped"),ConfirmText="Done"})
end
actions.testWebhook = function()
    readWebhookField()
    eventSequence+=1
    webhook:enqueue("test",{message="Anime Champions X connection test"},"test/"..eventSequence,true)
    notify(webhook.message)
end
local farmTab, status, rewardStatus, webhookStatus, performanceStatus, traitStatus
local serviceLabels={}
for _, page in ipairs(Pages) do
    local tab = window:Tab({ Name = page.name, Columns = page.columns or 2 })
    if page.name == "Farm" then farmTab = tab end
    for _, definition in ipairs(page.sections) do
        local section = tab:Section({ Name = definition[1], Side = definition[2] })
        if page.name == "Farm" and definition[1] == "Auto Farm" then status = section:Label("Stopped") end
        if page.name == "Farm" and definition[1] == "Performance" then performanceStatus = section:Label("Off") end
        if page.name == "Champions" and definition[1] == "Traits" then traitStatus = section:Label("Ready") end
        if page.name == "Quests" and definition[1] == "Quests" then rewardStatus = section:Label("Checking quests and rewards") end
        if page.name == "Webhook" and definition[1] == "Discord Connection" then webhookStatus = section:Label(webhook.message) end
        if (page.name=="Summon" and definition[1]=="Auto Summon") or page.name=="Shops" then table.insert(serviceLabels,section:Label("Ready")) end
        if page.name=="Summon" and definition[1]=="Auto Summon" then
            local maximum,extra=LiveGame.pullCapacity(settings.values.banner)
            capacityLabel=section:Label(string.format("Summon limit: %d · Extra pulls: %d",maximum,extra))
        end
        local order = definition[4]
        if order then
            section:Label(order == "priority" and "Highest eligible activity controls movement." or "Highest ranked available card wins the vote.")
            orders[order] = OrderList.new(section.Content, window.Maid, function(value) settings.values[order] = value end)
            local labels={} for _,item in ipairs(catalogs.cards) do labels[item.id]=item.label end
            orders[order]:set(settings.values[order],order=="cards" and labels or {})
        end
        for _, field in ipairs(definition[3]) do
            if field.kind == "Button" then
                section:Button():Add(field.name, function()
                    if actions[field.id] then actions[field.id]() end
                end)
            elseif field.kind == "WebhookAddress" then
                webhookInput = section:Textbox({ Name = field.name, Flag = "live.webhookAddress", Default = "",
                    Placeholder = "Paste your Discord webhook URL", Callback = function(value) webhook:setAddress(value) end })
            else
                local config = { Name = field.name, Flag = "live." .. field.id, Default = settings.values[field.id],
                    Min = field.min, Max = field.max, Decimals = field.step, Finished = field.kind == "Textbox", Placeholder = field.placeholder,
                    Tooltip = field.info }
                if field.id=="bossReady" or field.id=="missionReady" then config.Tooltip="Wait until every equipped champion reaches the displayed enemy level." end
                if field.id=="pulls" then config.Tooltip="Maximum follows your purchased summon capacity.";config.Decimals=1 end
                if field.catalog then
                    config.Multi, config.Items, config.ItemTooltips = field.multi, {}, {}
                    for _, item in ipairs(catalogs[field.catalog]) do
                        table.insert(config.Items, item.label)
                        config.ItemTooltips[item.label]=item.description or item.label
                    end
                    config.Default = map(config.Default, catalogs[field.catalog])
                    if field.id == "statsResources" or field.id == "stopTraits" then config.Search = true end
                end
                config.Callback = function(value)
                    if syncing or state.destroyed then return end
                    if field.catalog then value = map(value, catalogs[field.catalog], true) end
                    local ok, message = settings:set(field.id, value, catalogs)
                    if not ok then notify(message); sync(); return end
                    if field.id == "questTasks" and not value and settings.values.questFeed then state.setOption("questFeed",false) end
                    if field.id == "farm" then applyFarmToggle(value) end
                    if updateView and field.id == "blackScreen" then updateView(true) end
                    if field.id == "zoneQueue" then target=nil; zones:reset() end
                    if field.id=="targetingMode" or field.id=="enemyCategory" or field.id=="biggerGroupsFirst" then target=nil end
                    if field.id=="equippedOnly" then actions.refresh() end
                    if field.id=="banner" then actions.refresh()end
                    if connected[field.id] then rewards:reset() end
                    if field.kind=="Toggle" then controllers:reset(); gameActions.failures=0 end
                end
                controls[field.id] = section[field.kind](section, config)
            end
        end
    end
end
local heartbeat
local Performance = bundled.Performance()
local lighting = game:GetService("Lighting")
local optimizer, performanceKey, performanceError
local performanceBusy = false
local rendering = bundled.Rendering().new(function(enabled) return RunService:Set3dRenderingEnabled(enabled) end)
local itemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local function showGame()
    local wasSyncing = syncing
    syncing = true
    settings.values.blackScreen = false
    controls.blackScreen:Set(false)
    syncing = wasSyncing
    updateView(true)
end
local overlay = bundled.FarmOverlay().new(player, showGame, function(id)
    local item = itemDefs.get(id)
    return item.displayName, item.icon
end)

updateView = function(force)
    local values = settings.values
    rendering:update(values.blackScreen, os.clock(), force)
    overlay:setView(values.blackScreen, rendering.disabled or rendering.uncertain)

    local warning
    if rendering.uncertain then
        if rendering.attempts < 3 then warning = "Retrying 3D rendering…"
        elseif rendering.requested then warning = "Could not disable 3D rendering"
        else warning = "Could not restore 3D · try Show Game again" end
    end
    performanceStatus:SetText(warning or performanceError or (optimizer and optimizer.warning)
        or (optimizer and optimizer.appliedFPS and ("FPS limit: " .. optimizer.appliedFPS))
        or (rendering.disabled and "3D rendering off")
        or (optimizer and "Boost FPS active") or "Off")
end

local function updatePerformance(mainTick)
    if not mainTick and not optimizer then return end
    if performanceBusy then return end
    performanceBusy = true
    local ok, message = pcall(function()
        if not mainTick then optimizer:step(); return end
        local values = settings.values
        local limit = values.limitFPS and values.fpsCap or 0
        local key = tostring(values.boostFPS) .. "/" .. limit
        if key ~= performanceKey then
            performanceKey, performanceError = key, nil
            if optimizer then optimizer:destroy(); optimizer = nil end
            if state.destroyed then return end
            if values.boostFPS or limit > 0 then
                optimizer = Performance.new({ BoostFPS = values.boostFPS, FPSCap = limit }, { world = workspace, lighting = lighting,
                    players = Players, terrain = workspace:FindFirstChildOfClass("Terrain") }, {
                    touch = input.TouchEnabled,
                    setFPS = setfpscap or environment.setfpscap or environment.set_fps_cap,
                    getFPS = getfpscap or environment.getfpscap or environment.get_fps_cap,
                    meshPerformance = Enum.RenderFidelity.Performance,
                    smooth = Enum.Material.SmoothPlastic, pause = task.wait,
                    quality = function() return engineSettings().Rendering, Enum.QualityLevel.Level01 end,
                })
            end
        end

        if optimizer then optimizer:step() end
    end)
    if not ok then
        if optimizer then pcall(optimizer.destroy, optimizer); optimizer = nil end
        performanceError = "Performance mode stopped"
        if not state.destroyed then performanceStatus:SetText(performanceError) end
        state.performanceError = tostring(message)
    end
    performanceBusy = false
end

local unloadUI = ui.Unload
function state.unload()
    if state.destroyed then return end
    if state.reconnect then state.reconnect:close() end
    if state.teleportConnection then state.teleportConnection:Disconnect() end
    stop()
    state.destroyed = true
    if heartbeat then heartbeat:Disconnect() end
    rendering:update(false, os.clock(), true)
    for _ = 1, 2 do
        if not rendering.uncertain then break end
        task.wait(0.1)
        rendering:update(false, os.clock(), true)
    end
    while performanceBusy do task.wait() end
    if optimizer then optimizer:destroy(); optimizer = nil end
    controllers:destroy()
    zones:clear()
    tracker:destroy()
    overlay:destroy()
    unloadUI(ui)
    if environment.AnimeChampionsDashboard == state then environment.AnimeChampionsDashboard = nil end
end
do
    local slots = farmTab:Section({ Name = "Saved Teams · This Device", Side = 2 })
    local lineup = bundled.LiveLineup()
    local rules = require(ReplicatedStorage.Shared.ChampionRules)
    function state.withSlot(slot, temporary, action)
        if not slot or slot == 0 then return action() end
        if state.switchingTeam then return false, "Waiting for team switch" end
        local file = "NightfallTeam_" .. player.UserId .. "_" .. slot .. ".json"
        if type(isfile) ~= "function" or type(readfile) ~= "function" or not isfile(file) then
            return false, "Save team slot " .. slot .. " first"
        end
        local loaded, target = pcall(function() return HttpService:JSONDecode(readfile(file)) end)
        if not loaded or type(target) ~= "table" then return false, "Cannot read saved team " .. slot end
        local function current() return LiveGame.read("EquippedChampions") end
        local function equip(ids)
            local team, reason = lineup.validate(ids, LiveGame.read("Champions"), LiveGame.read("EquipSlots"), rules)
            if not team then return false, reason end
            if fusion.peek(transition.Active) then return false, "Travel in progress" end
            if globals.TeamChangeBlock and fusion.peek(globals.TeamChangeBlock) then return false,"Team changes are locked" end
            network.SetEquippedChampions:FireServer(team)
            local deadline = os.clock() + 5
            repeat
                task.wait(0.1)
                if lineup.same(current(), team) then return true end
            until os.clock() >= deadline
            return false, "Team switch not confirmed"
        end
        state.switchingTeam = true
        local ok, success, message, review = pcall(lineup.withTeam,target,temporary,current,equip,action)
        state.switchingTeam = false
        if not ok then return false, tostring(success) end
        if review then notify(message) end
        return success, message, review
    end
    local function useSlot(slot, save)
        if state.switchingTeam then return notify("Waiting for team switch") end
        local file = "NightfallTeam_" .. player.UserId .. "_" .. slot .. ".json"
        if type(isfile) ~= "function" or type(readfile) ~= "function" or type(writefile) ~= "function" then
            return notify("Local files are unavailable")
        end
        if not save and not isfile(file) then return notify("Team slot " .. slot .. " is empty") end
        local source
        if save then source = LiveGame.read("EquippedChampions")
        else source = HttpService:JSONDecode(readfile(file)) end
        local team, reason = lineup.validate(source, LiveGame.read("Champions"), LiveGame.read("EquipSlots"), rules)
        if not team then return notify(reason) end
        if save then
            writefile(file, HttpService:JSONEncode(team))
            notify("Saved " .. #team .. " champions in slot " .. slot)
        elseif fusion.peek(transition.Active) then
            notify("Wait for travel to finish")
        else
            network.SetEquippedChampions:FireServer(team)
            notify("Requested team " .. slot)
        end
    end
    for slot = 1, 5 do
        for _, save in ipairs({true, false}) do
            slots:Button():Add((save and "Save current team · " or "Equip team · ") .. slot, function()
                if not pcall(useSlot, slot, save) then notify("Unable to use team slot " .. slot) end
            end)
        end
    end
end
local profiles = farmTab:Section({ Name = "Preferences", Side = 2 })
profiles:Button():Add("Unload", function() task.defer(state.unload) end)
profiles:Button():Add("Export JSON", function()
    ui:Prompt({ Title = "Copy preferences", Default = HttpService:JSONEncode(settings.values), ConfirmText = "Done" })
end)
profiles:Button():Add("Import JSON", function()
    ui:Prompt({ Title = "Paste preferences", Confirm = function(raw)
        local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
        if not ok or type(value) ~= "table" then notify("Enter a JSON object"); return end
        stop(); settings:restore(value, catalogs, cardIds()); settings.values.farm = false
        for _,id in ipairs(transactionFlags) do settings.values[id]=false end
        sync()
    end })
end)
local retreating = false
local lastOrder, nextTick, cooldown = 0, 0, 0
local lastCatalogCheck=0
local catalogSignature=""
local function castAbilities(now)
    local values=settings.values
    if not values.abilities then return end
    local engaged=focus.resolve()
    for pack in pairs(engaged and engaged.packSet or {}) do
        if not values.guardBreak or guard:canUse(pack,now) then
            for slot,uid in ipairs(fusion.peek(roster.ActiveRoster) or {}) do
                if abilities.IsReady(uid) then abilities.ActivateBySlotIndex(slot) end
            end
            return
        end
    end
end
local visitedSpawns = setmetatable({}, {__mode = "k"})
local nextSearch = 0
local function searchWorld(now, area, root, character, values)
    if not area or area == Overworld.CITY_ID or now < nextSearch then return end
    nextSearch = now + 1.6
    local config = Overworld.getWorld(area)
    if not config or not config.enemyDrawDistance or not config.packs or not config.levels then return end
    local maps = workspace:FindFirstChild("Maps")
    local map = maps and maps:FindFirstChild(area)
    local folder = map and map:FindFirstChild("Enemies")
    if not folder then return end
    local marker = Targeting.nextSpawn(folder:QueryDescendants("BasePart[$PackVariant]"), config,
        root.Position, values, enemySelections, visitedSpawns, now)
    if not marker then return end
    state.lastSearch = {area = area, region = marker.Parent.Name, distance = math.floor((marker.Position-root.Position).Magnitude), at = now}
    state.overlayActivity = "Searching " .. marker.Parent.Name
    status:SetText(state.overlayActivity)
    character:PivotTo(CFrame.new(marker.Position + Vector3.new(0, 4, 0)))
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    return true
end
local function tick(now)
    if syncing then return end
    state.enemiesLeft = 0
    local mode = fusion.peek(globals.GamemodeId)
    local worldId = mode == "overworld" and LiveGame.world() or nil
    local giftWorld = giftDestination(worldId)
    zones:show(worldId)
    local useZones = mode == "overworld" and state.running and settings.values.zoneQueue and not giftWorld
    if not useZones then zones:highlight(nil) end
    -- World drops are collected by the game at any distance.
    if mode ~= "overworld" then controllers:collectDrops() end
    webhookStatus:SetText(webhook.message)
    if fusion.peek(transition.Active) then status:SetText("Waiting for instance transition"); return end
    local defending=mode=="defense" and settings.values.defense
    local defenseLabel,goal,farmEnemies
    if defending then
        local ended
        farmEnemies=enemies()
        defenseLabel,ended=defense:update(settings.values,now,controllers.runs,#farmEnemies>0)
        state.defenseLabel=defenseLabel
        state.overlayActivity=defenseLabel
        local maps=workspace:FindFirstChild("Maps")
        goal=Defense.crystal(maps and maps:FindFirstChild("primary"))
        if ended then target=nil; state.active=nil; status:SetText(defenseLabel); return end
    else
        state.defenseLabel=nil
        defense:reset()
    end
    castAbilities(now)
    if now-lastCatalogCheck>=3 then
        lastCatalogCheck=now
        refresh()
        local signature=HttpService:JSONEncode(catalogs)
        if signature~=catalogSignature then
            catalogSignature=signature
            settings:restore(settings.values,catalogs,cardIds())
            sync()
            target=nil
        end
    end
    if not defending and not gameActions.busy and not controllers.busy then rewards:tick(now) end
    rewardStatus:SetText(rewards.message)
    if rewards.moving then status:SetText(rewards.message); return end
    local maximumRank=math.huge
    local zoneIndex, zoneEnemies
    local queue = useZones and zones.worlds[worldId] or nil
    if useZones then
        if queue then zoneIndex, zoneEnemies = ZoneQueue.select(queue.centers, queue.cursor, enemies()) end
        if zoneIndex then maximumRank = table.find(settings.values.priority, "Auto Farm") or 99 end
    elseif (state.running or settings.values.christmasGifts) and mode=="overworld" then
        farmEnemies=enemies()
        for _,enemy in ipairs(farmEnemies) do
            if Targeting.gift(enemy,settings.values,mode) or state.running and Targeting.allowed(enemy,settings.values) then
                maximumRank=table.find(settings.values.priority,"Auto Farm") or 99
                break
            end
        end
    end
    local destination = giftWorld
    if giftWorld then
        maximumRank = table.find(settings.values.priority,"Auto Farm") or 99
    elseif state.running and worldId and not useZones and not settings.values.newest and maximumRank == math.huge then
        destination = Targeting.destination(settings.values.targets, enemyWorlds, worldId)
        if destination and destination ~= worldId then maximumRank = table.find(settings.values.priority,"Auto Farm") or 99 end
    end
    local controllerRank=maximumRank
    if settings.values.summon then
        local summon=gameActions:summonPlan(settings.values,LiveGame.read("Items") or {})
        if summon then controllerRank=math.min(controllerRank,(table.find(settings.values.priority,"Auto Summon") or 99)-0.5) end
    end
    if not defending and not rewards.busy and not gameActions.busy then controllers:tick(now,controllerRank) end
    traitStatus:SetText(controllers.traitMessage or "Ready")
    if controllers.busy then status:SetText(controllers.message); return end
    if not rewards.busy then gameActions:tick(now,maximumRank,giftWorld ~= nil) end
    for _,label in ipairs(serviceLabels) do label:SetText(gameActions.message) end
    if gameActions.busy then status:SetText(gameActions.message); return end
    if destination and destination ~= worldId and not rewards.busy and (giftWorld or not settings.values.newest) then
        target = nil
        if now >= nextFarmTravel then
            nextFarmTravel = now + 12
            local ok, reason = gameActions:travel(destination)
            if not ok then status:SetText(reason); return end
        end
        status:SetText((giftWorld and "Traveling to Christmas gift · " or "Traveling to selected enemies · ") .. Overworld.getAreaName(destination))
        return
    end
    local giftMode = mode=="overworld" and settings.values.christmasGifts
    if not defending and not giftMode and not state.running and not settings.values.missions and not settings.values.raids and not settings.values.boss then status:SetText(controllers.message); return end
    local values = settings.values
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        state.active = nil; target = nil; status:SetText("Waiting for respawn"); return
    end
    if values.retreat and not defending then
        local health = controllers:teamHealth()
        local waiting = Targeting.shouldRetreat(retreating, health, values.retreatBelow, values.returnAt)
        if waiting and not retreating then network.RetreatUnits:FireServer(); target = nil end
        retreating = waiting
        if waiting then status:SetText("Waiting for health recovery"); return end
    else
        retreating = false
    end
    local best
    local questTargets = values.questFirst and rewards:questTargets() or {}
    local instanceCombat=Targeting.instanceCombat(mode,values,state.running)
    if useZones then
        if not zoneIndex then
            zones:highlight(queue and queue.markers[queue.cursor])
            state.active = nil
            target = nil
            status:SetText(queue and "Zone Queue · Waiting for enemies" or "Zone Queue · Add a zone to start")
            return
        end
        if zoneIndex ~= queue.cursor then target = nil end
        queue.cursor = zoneIndex
        zones:highlight(queue.markers[zoneIndex])
    end
    for _, enemy in ipairs(useZones and zoneEnemies or farmEnemies or enemies()) do
        enemy.questTarget = questTargets[enemy.character] or questTargets["*"] or false
        if useZones or Targeting.gift(enemy,values,mode) or defending or (instanceCombat or state.running) and Targeting.allowed(enemy,values,instanceCombat) then
            enemy.distance = (enemy.position - root.Position).Magnitude
            if goal then enemy.toCrystal=(enemy.position-goal).Magnitude end
            best=Targeting.pick(best,enemy,target,values,mode)
            state.enemiesLeft += enemy.remaining
        end
    end
    local enemy=best
    if not enemy and giftMode and not state.running then
        state.active=nil; target=nil; status:SetText("Waiting for a Christmas gift in this world"); return
    end
    if not enemy then
        state.active, target = nil, nil
        if state.running and worldId and not useZones and not giftWorld and not rewards.busy
            and searchWorld(now, worldId, root, character, values) then return end
        status:SetText(defenseLabel or "Waiting for eligible enemies. Check category, selected types and level cap.")
        return
    end
    if enemy.id ~= target then target, targetSince, teamWaitUntil = enemy.id, now, nil end
    if now - targetSince > 90 then
        target = nil; network.RetreatUnits:FireServer(); cooldown = now + 5
        state.error = "Target timed out. Retrying in 5 seconds"; return
    end
    state.active = defending and "Defense" or "Auto Farm"
    local activity = defenseLabel or useZones and string.format("Zone %d/%d", zoneIndex, #queue.centers) or "Auto Farm"
    if Targeting.gift(enemy,values,mode) then activity="Christmas gift" end
    local waitForTeam = mode == "raid" and values.raidWaitForTeam or mode == "overworld" and values.waitForTeam
    state.overlayActivity = activity .. " · " .. enemy.label
    status:SetText(activity .. " · " .. enemy.label .. " · " .. math.floor(enemy.distance) .. " studs")
    if enemy.distance > 12 then
        local checkAt = defending and Defense.settle(enemy.distance,targetSince,now,lastOrder)
        local destination = enemy.position + Vector3.new(0, 3, 8)
        character:PivotTo(CFrame.lookAt(destination, enemy.position))
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        enemy.distance = (enemy.position - root.Position).Magnitude
        if waitForTeam then teamWaitUntil = teamWaitUntil or now + 6 end
        if checkAt then nextTick=checkAt; return end
    end
    local engaged = focus.resolve()
    if enemy.distance <= range and not (engaged and engaged.packSet[enemy.id]) and now - lastOrder >= 1 then
        if waitForTeam and teamWaitUntil and now < teamWaitUntil and not controllers:teamNear(root.Position) then
            state.overlayActivity = activity .. " · Waiting for team"
            status:SetText(state.overlayActivity)
            return
        end
        local serverId = replicator:get_server_entity(enemy.id)
        if serverId then
            network.EngagePack:FireServer(serverId)
            lastOrder, teamWaitUntil = now, now
        end
    end
end
local nextOverlay = 0
syncing = false
heartbeat = RunService.Heartbeat:Connect(function()
    local now = os.clock()
    if state.destroyed then return end
    if state.reconnect and state.reconnect.due then return end
    guard:update(now)
    local mainTick = now >= nextTick
    if mainTick then
        nextTick = now + 0.4
        updateView()
    end
    updatePerformance(mainTick)
    if state.destroyed then return end
    if not mainTick and (not gameActions.shopActive or syncing or now < cooldown or controllers.busy
        or rewards.busy or rewards.moving or fusion.peek(transition.Active)) then
        return
    end
    local ok, message = xpcall(function()
        if not mainTick then gameActions:tickShop(now); return end
        tracker:tick(now)
        if overlay:isVisible() and now >= nextOverlay then
            local activity = state.defenseLabel or state.enemiesLeft > 0 and state.overlayActivity
                or (state.running and "Waiting for enemies" or "Auto Farm idle")
            overlay:update(activity, state.enemiesLeft, tracker:snapshot(now,true))
            nextOverlay = now + 1
        end
        webhook:tick(now)
        if now < cooldown then status:SetText(state.error or "Retry cooldown"); return end
        tick(now)
    end, debug.traceback)
    if ok then
        if mainTick then state.attempts = 0 end
    else
        state.attempts += 1
        state.error = tostring(message)
        cooldown = now + math.min(15, 2 ^ state.attempts)
        status:SetText("Error · " .. state.error)
        if state.attempts >= 3 then stop(); if settings.values.defense then state.setOption("defense",false) end; notify(state.error) end
    end
end)
state.status = function() return { running = state.running, active = state.active, error = state.error,
    rewards = rewards.message, claimed = rewards.claimed, failures = rewards.failures, gameActions=gameActions.message,controllers=controllers.message,webhook=webhook.message } end
state.catalogs = function() return catalogs end
state.summonCapacity=function()local maximum,extra=LiveGame.pullCapacity(settings.values.banner);local _,sliderMaximum=controls.pulls:GetRange();return {maximum=maximum,extraPulls=extra,sliderMaximum=sliderMaximum}end
state.stats = function() return tracker:snapshot(os.clock()) end
state.audit = function()
    local pending={}
    for _,page in ipairs(Pages) do
        for _,section in ipairs(page.sections) do
            for _,field in ipairs(section[3]) do
                if field.kind=="Toggle" and not connected[field.id] then table.insert(pending,field.name) end
            end
        end
    end
    return {pending=pending,world=LiveGame.world(),mode=fusion.peek(globals.GamemodeId),placeId=game.PlaceId}
end
state.setOption = function(id, value)
    if id == "blackOverlay" or id == "disable3D" then id = "blackScreen" end
    local ok, message = settings:set(id, value, catalogs)
    if not ok then error(message) end
    if id == "blackScreen" then updateView(true) end
    if id == "questTasks" and not value then settings.values.questFeed=false end
    if id == "farm" then applyFarmToggle(settings.values.farm) end
    if id == "zoneQueue" then target=nil; zones:reset() end
    if id=="targetingMode" or id=="enemyCategory" or id=="biggerGroupsFirst" then target=nil end
    if connected[id] then rewards:reset() end
    if settings.fields[id].kind=="Toggle" then controllers:reset(); gameActions.failures=0 end
    sync()
end
state.start = function() state.setOption("farm", true) end
state.stop = stop
-- Native Settings actions share the dashboard's cleanup and profile guards.
local getConfig, loadConfig = ui.GetConfig, ui.LoadConfig
function ui:GetConfig()
    local profile = HttpService:JSONDecode(getConfig(self))
    profile.__HubAutoExecute = nil
    profile["live.webhookAddress"] = nil
    profile.__ActivityPriority = settings.values.priority
    profile.__RaidCards = settings.values.cards
    profile.__Preferences=table.clone(settings.values)
    profile.__TrackerPosition=tracker:position()
    return HttpService:JSONEncode(profile)
end
function ui:LoadConfig(raw)
    local decodedOk, profile = pcall(HttpService.JSONDecode, HttpService, raw)
    if not decodedOk or type(profile) ~= "table" then return false, "Enter a JSON object" end
    profile.__HubAutoExecute = nil
    stop()
    profile["live.farm"] = false
    for _,id in ipairs(transactionFlags) do profile["live." .. id]=false end
    profile["live.webhookAddress"] = nil
    if profile["live.blackScreen"] == nil and (profile["live.blackOverlay"] ~= nil or profile["live.disable3D"] ~= nil) then
        profile["live.blackScreen"] = profile["live.blackOverlay"] == true or profile["live.disable3D"] == true
    end
    syncing = true
    local ok, message = loadConfig(self, HttpService:JSONEncode(profile))
    if ok then
        local values = type(profile.__Preferences)=="table" and profile.__Preferences or table.clone(settings.values)
        if type(profile.__Preferences)~="table" then
            for id, field in pairs(settings.fields) do
                local value = self:GetFlag("live." .. id)
                if field.catalog then value = map(value, catalogs[field.catalog], true) end
                values[id] = value
            end
        end
        values.priority = profile.__ActivityPriority or values.priority
        values.cards = profile.__RaidCards or values.cards
        values.farm = false
        for _,id in ipairs(transactionFlags) do values[id]=false end
        settings:restore(values, catalogs, cardIds())
        rewards:reset()
    end
    sync()
    if ok then tracker:setPosition(profile.__TrackerPosition) end
    return ok, message
end
function ui:Unload() state.unload() end
local settingsTab = ui:CreateSettingsPage(window)
do
    local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
    local startup = bundled.AutoExecute().new(game.GameId, queue, bundled.loader)
    local section = settingsTab:Section({ Name = "Startup", Side = 2 })
    local toggle
    toggle = section:Toggle({
        Name = "Auto Execute", Flag = "__HubAutoExecute", Default = startup.enabled,
        Tooltip = "Reopen Nightfall Hub after teleports within Anime Champions X. Defaults on each launch.",
        Callback = function(value)
            if value and not startup.available then
                if toggle then toggle:Set(false) end
                notify("Auto Execute requires teleport queue support.")
                return
            end
            startup.enabled = value
        end,
    })
    local cfg={AutoReconnect=startup.available,ReconnectDelay=10,MaxReconnectAttempts=5}
    local enabled=section:Toggle({
        Name="Auto Reconnect",Flag="__HubReconnect",Default=cfg.AutoReconnect,
        Tooltip="Rejoin on connection loss or timeout. Requires Auto Execute.",
        Callback=function(value) cfg.AutoReconnect=value end,
    })
    local delayControl=section:Slider({Name="Reconnect delay (seconds)",Flag="__HubReconnectDelay",
        Min=1,Max=120,Decimals=1,Default=10,Callback=function(value) cfg.ReconnectDelay=value end})
    local attempts=section:Slider({Name="Max reconnect attempts",Flag="__HubReconnectTries",
        Min=1,Max=10,Decimals=1,Default=5,Callback=function(value) cfg.MaxReconnectAttempts=value end})
    function state.resumeConnection(raw)
        local saved=HttpService:JSONDecode(raw)
        enabled:Set(saved.config.AutoReconnect)
        delayControl:Set(saved.config.ReconnectDelay)
        attempts:Set(saved.config.MaxReconnectAttempts)
        if not saved.values then return end
        settings:restore(saved.values,catalogs,cardIds())
        for _,id in ipairs(transactionFlags) do settings.values[id]=false end
        settings.values.farm=false
        sync()
        if saved.defense then state.setOption("defense",true)
        elseif saved.farm then state.start() end
        notify("Reconnected to Anime Champions X.")
    end
    local function depart(rejoining)
        if state.destroyed or not startup.enabled then return false end
        local saved={config=cfg}
        if rejoining then
            saved.values=table.clone(settings.values)
            saved.values.webhookAddress=nil
            saved.farm=state.running
            saved.defense=settings.values.defense
        end
        local resume=string.format([[
local reopened=getgenv().AnimeChampionsDashboard
if reopened and reopened.resumeConnection then reopened.resumeConnection(%q) end
]],HttpService:JSONEncode(saved))
        if not rejoining then resume..=Defense.resume(settings.values) end
        local message=startup:depart(resume)
        if message then notify(message) end
        return startup.queued
    end
    if startup.available then
        state.reconnect=bundled.Reconnect().watch(cfg,player,function() return depart(true) end,function() return startup.enabled end)
        state.teleportConnection = player.OnTeleport:Connect(function(phase)
            if state.destroyed then return end
            if phase == Enum.TeleportState.Failed then startup.queued = false end
            if phase == Enum.TeleportState.Started or phase == Enum.TeleportState.InProgress then
                depart(false)
            end
        end)
    end
end
notify("Loaded. Choose a targeting mode and enable Auto Farm. Enemy selection is optional.")
