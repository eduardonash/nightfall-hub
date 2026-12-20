local function toggle(id, name, default, info)
	return { id = id, name = name, default = default == true, kind = "Toggle", info = info }
end
local function slider(id, name, min, max, default, info, step)
	return { id = id, name = name, default = default, kind = "Slider", min = min, max = max, info = info, step = step }
end
local function select(id, name, catalog, multi, default, info)
	return { id = id, name = name, catalog = catalog, multi = multi, default = default or (multi and {} or ""), kind = "Dropdown", info = info }
end
local function input(id, name, default, placeholder)
	return { id = id, name = name, default = default, placeholder = placeholder, kind = "Textbox" }
end
local function button(id, name)
	return { id = id, name = name, kind = "Button" }
end

return {
	{ name = "Farm", sections = {
		{ "Auto Farm", 1, {
			toggle("farm", "Auto Farm"),
			toggle("antiAFK", "Anti-AFK", true, "Send a keepalive input when Roblox reports that you are idle."),
			toggle("nearest", "Auto Attack Nearest", false, "Allows unlisted enemies when no target filters are selected."),
			select("targets", "Target Enemies", "enemies", true),
			select("preferred", "Priority Enemies", "enemies", true),
			button("refresh", "Refresh Enemy List"),
			toggle("shiny", "Shiny Enemies First"),
			toggle("biggerGroupsFirst", "Bigger Groups First", false, "Clear the largest eligible group first, then check again. Equal-sized groups use your other targeting preferences."),
			toggle("waitForTeam", "Wait For Team", false, "After teleporting to an enemy, wait for your team to catch up before attacking. Raids have a separate toggle."),
			slider("maxLevel", "Max Enemy Level", 0, 100, 0, "Zero allows all levels."),
			toggle("questFirst", "Quest Targets First", true),
		} },
		{ "Performance", 1, {
			toggle("boostFPS", "Boost FPS", false, "Reduce textures, shadows, effects and water detail in small batches. Simplify materials and lower rendering quality where supported. Turn off to restore."),
			toggle("limitFPS", "Enable FPS Limit", false, "Apply the chosen cap. Turning this off keeps your chosen number."),
			slider("fpsCap", "FPS Limit", 1, 240, 30, "Used when Enable FPS Limit is on. Requires executor support."),
			toggle("blackScreen", "Black Screen Mode", false, "Show the farming overlay and disable 3D rendering where supported."),
		} },
		{ "World Bosses", 1, {
			toggle("boss", "Auto World Boss"), toggle("bossReady", "Wait Until Strong Enough", true),
			toggle("bossRepeat", "Repeat Cleared Boss"), select("bossChoice", "Boss To Repeat", "bosses"),
		} },
		{ "Zone Queue", 1, {
			toggle("zoneQueue", "Use Zone Queue", false, "Farm every eligible enemy within 25 studs of each marker, in placement order. Applies in the overworld."),
			button("addZone", "Add Zone"), button("clearZones", "Clear Zones"),
		} },
		{ "Combat", 2, {
			toggle("abilities", "Auto Abilities", true), toggle("guardBreak", "Abilities On Guard Break", true),
			toggle("drops", "Auto Collect Drops", true),
		} },
		{ "World", 2, {
			select("world", "Travel To", "worlds"), button("travel", "Travel"),
			toggle("newest", "Farm Newest World"), toggle("chests", "Auto Open Chests", true),
			toggle("questItems", "Auto Quest Items", true), toggle("repair", "Auto Repair & Upgrade"),
			toggle("christmasGifts", "Auto Christmas Gifts", false, "Travel to detected gifts in unlocked worlds. Works without Auto Farm. Temporarily takes priority over Zone Queue and newest-world travel."),
			select("repairs", "Repairs To Buy", "repairs", true),
		} },
	} },
	{ name = "Champions", sections = {
		{ "Team", 1, {
			toggle("equip", "Auto Equip Best"), toggle("ascend", "Auto Ascend"),
			toggle("ascendMythic", "Ascend Mythics"), toggle("evolve", "Auto Evolve"),
		} },
		{ "Traits", 1, {
			select("traitChampion", "Champions", "champions"), button("refreshTrait", "Refresh Champions"),
			select("traitSlot", "Trait Slot", "slots", false, "1"), select("stopTraits", "Stop On Traits", "traits", true),
			toggle("reroll", "Auto Reroll Trait", false, "Keeps rolling until a selected trait appears. Any trait outside Stop On Traits can be replaced."),
			slider("rerollDelay", "Reroll Delay (seconds)", 0.1, 5, 1, "Minimum time between rolls. The hub waits longer if the game requests it.", 0.05),
		} },
		{ "Leveling", 2, {
			toggle("feed", "Auto Feed Team"), select("fruits", "Fruits", "fruits", true),
			select("levelChampions", "Champions To Level", "champions", true), button("refreshFeed", "Refresh Champions"),
			toggle("buyFruit", "Buy Fruit For Feeding"), input("keepGold", "Keep Gold", "0", "0"),
		} },
		{ "Dismantle", 2, {
			toggle("dismantle", "Auto Dismantle"), select("dismantleRarities", "Rarities to Dismantle", "rarities", true),
			toggle("keepAscended", "Keep Ascended", true), toggle("onlyFull", "Only When Storage Is Full", true),
		} },
	} },
	{ name = "Summon", sections = {
		{ "Auto Summon", 1, {
			select("banner", "Banner", "banners"),
            select("holidayCurrency", "Holiday Currency", "holidayCurrencies", false, "choose", "Holiday Banner only. Never spends the other currency."),
            select("booster", "Luck Booster", "boosters"),
			slider("pulls", "Pulls Per Summon", 1, 10, 10, "Maximum follows your purchased summon capacity."), toggle("summon", "Auto Summon"),
			slider("summonTeamSlot", "Summon Team Slot", 0, 5, 0, "0 keeps the current team. Slots 1–5 use Saved Teams."),
			slider("summonBudget", "Session Summon Budget", 0, 100000, 0, "0 is unlimited. Counts attempted banner costs until the hub reloads.", 50),
		} },
		{ "Options", 2, { toggle("unlockBanners", "Auto Unlock Banners") } },
	} },
	{ name = "Quests", sections = {
		{ "Quests", 1, { toggle("accept", "Auto Accept Quests", true), toggle("claim", "Auto Claim Quests", true), toggle("questTasks", "Do Quest Tasks", false, "Only runs permitted tasks below. Auto Feed Team and Auto Quest Items are independent.") } },
        { "Quest Permissions", 1, {
            toggle("questCollect", "Collect Nearby Quest Items", true, "Collect quest items within 100 studs."),
            toggle("questEquip", "Allow Team Changes", false, "Allow equip objectives to change your lineup."),
            select("questChampion", "Quest Champion", "champions", false, "", "Choose one exact copy. It must be equipped to receive fruit."),
            select("questFruits", "Allowed Quest Fruits", "fruits", true, {}, "Empty blocks all fruit. Quest tasks never buy fruit."),
            toggle("questFeed", "Allow One Quest Feed", false, "Use one approved fruit for a feeding or leveling objective. Turns off before sending the request."),
        } },
		{ "Rewards", 2, { toggle("daily", "Auto Daily Bonus", true), toggle("milestones", "Auto Milestones", true), toggle("discoveries", "Auto Index Rewards", true),
			toggle("pass", "Auto Champion Pass", true), toggle("freeRewards", "Auto Claim Free Rewards", true) } },
	} },
	{ name = "Gamemodes", sections = {
		{ "Defense", 1, {
            toggle("defense", "Auto Defense", false, "Queue solo or ready an existing Defense lobby. Protect the crystal independently of Auto Farm."),
            toggle("defenseCards", "Auto Pick Upgrades", true),
            select("defensePreferred", "Preferred Upgrade", "defenseOptions", false, "might"),
            toggle("defenseWaves", "Start Next Wave", true),
            toggle("defenseRetry", "Retry Defense", true),
        } },
        { "Missions", 1, { toggle("missions", "Auto Missions"), toggle("missionReady", "Wait Until Strong Enough", true),
			toggle("skipScenes", "Skip Story Scenes", true) } },
		{ "After a Run", 1, {
			select("afterMission", "After A Mission", "afterRun", false, "world"),
			select("afterRaid", "After A Raid", "afterRun", false, "world"), toggle("vote", "Auto Vote"),
			slider("voteDelay", "Wait Before Voting", 0, 60, 5), toggle("leaveJoined", "Leave If Someone Joined You"),
		} },
		{ "Retreat", 1, {
			toggle("retreat", "Auto Retreat"), slider("retreatBelow", "Retreat Below HP %", 0, 99, 30),
			slider("returnAt", "Return At HP %", 1, 100, 80),
		} },
		{ "Challenge", 2, {
			select("raidChoice", "Raid", "raids"), slider("raidTier", "Raid Tier", 0, 10, 0),
			toggle("raids", "Auto Raid"), toggle("raidChests", "Collect Raid Chests"),
			slider("raidTeamSlot", "Raid Team Slot", 0, 5, 0, "Equip before selecting or readying a raid. 0 keeps your team."),
			slider("chestTeamSlot", "Chest Team Slot", 0, 5, 0, "Temporarily equip for all chest claims, then restore. 0 keeps your team."),
			toggle("useKeys", "Use Keys On Big Chests", true), toggle("raidBossFirst", "Raid Boss First", true),
			toggle("raidWaitForTeam", "Wait For Team", false, "After teleporting to an enemy in a raid, wait for your team to catch up before attacking."),
		} },
		{ "Raid Cards", 2, {}, "cards" },
	} },
	{ name = "Shops", sections = {
		{ "Merchant", 1, {
			select("offers", "Offers", "offers", true),
			slider("shopQuantity", "Amount", 1, 1, 1, "Uses the game's purchase limit. Auto Buy checks the selected offer's stock and affordability."),
			slider("shopDelay", "Buy Delay (seconds)", 0.1, 5, 0.25, "Minimum time after a successful purchase before Auto Buy can buy again.", 0.05),
			toggle("buy", "Auto Buy"),
		} },
	} },
	{ name = "Webhook", sections = {
		{ "Discord Connection", 1, {
			{ id = "webhookAddress", name = "Webhook URL", kind = "WebhookAddress" },
			toggle("webhook", "Enable Automatic Messages", false, "Enables Discord event alerts and scheduled stats reports. Manual sends are always available."),
			button("testWebhook", "Test Connection"),
			input("discordUser", "Mention User ID", "", "Optional numeric ID"),
			toggle("everyone", "Mention Everyone", false, "Adds an @everyone mention to messages sent to this webhook."),
		} },
		{ "Session Stats", 2, {
			select("statsResources", "Tracked Materials", "statsResources", true, {"gems", "gold"}, "Applies to the floating panel, black screen overlay and Discord stats reports."),
			toggle("showTracker", "Show Stats Panel", true, "Show the floating session stats panel."),
			button("resetStats", "Reset Session Stats"),
		} },
		{ "Stats Reports", 2, {
			toggle("statsWebhook", "Send Scheduled Reports", false, "Sends session stats for the tracked materials when automatic messages are enabled."),
			slider("statsInterval", "Report Interval (seconds)", 60, 3600, 300),
			button("sendStats", "Send Stats Now"),
		} },
		{ "Event Alerts", 1, {
			toggle("runResults", "Run Results", true),
			toggle("rareSummons", "Rare Summons", true),
			select("summonRarities", "Summon Rarities", "rarities", true, { "epic", "legendary", "mythic" }),
		} },
	} },
	{ name = "Priority", columns = 1, sections = { { "Activity order", 1, {}, "priority" } } },
}
