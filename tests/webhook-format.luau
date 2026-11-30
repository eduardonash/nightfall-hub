local Format = require("../src/WebhookFormat")
local stats = Format.embed("stats", {elapsedSeconds = 32, resources = {
    {id = "gems", name = "Gems", balance = 42014, earned = 0, perHour = 0},
    {id = "gold", name = "Gold", balance = 37396363, earned = 100, perHour = 11250},
}})
assert(stats.title == "Session Stats" and stats.description == "Session time **00:00:32**")
assert(#stats.fields == 2 and stats.fields[1].name == "💎 Gems")
assert(stats.fields[2].value == "**37,396,363** balance · **+100** this session · **~11,250/hr**")

local info = {
    activity = function() return "Curse City · Tier 6" end,
    item = function(id) if id == "gems" then return "Gems" end end,
    champion = function(champion) if champion.id == "rare" then return "Example", "Mythic" end end,
}
local run = Format.embed("run", {status = "victory", gamemodeId = "raid", clearTimeSeconds = 85, rewards = {
    {kind = "Item", itemId = "gems", amount = 30}, {kind = "Item", itemId = "gems", amount = 20},
}}, info)
assert(run.title == "Raid completed" and run.description == "Curse City · Tier 6 · Duration **00:01:25**")
assert(run.fields[1].value == "💎 Gems · **+50**")
local summon = Format.embed("summon", {{id = "common"}, {id = "rare", shiny = true}}, info)
assert(summon.description == "**Example** · Mythic · Shiny")
assert(Format.embed("summon", {{id = "common"}}, info) == nil)
assert(Format.embed("test", {}).title == "Webhook Test")
print("Hub webhook embed formatting checks passed")
