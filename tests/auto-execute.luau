local Startup = require("../src/Dashboard/AutoExecute")
local calls = {}
local function queue(source) table.insert(calls,source) end
local active = Startup.new(123,queue,"return true")
assert(active.available and active.enabled)
active.enabled = false
active:depart()
assert(#calls == 0)
active.enabled = true
active:depart()
active:depart()
assert(#calls == 1)
assert(calls[1]:find("game.GameId ~= 123",1,true))
assert(calls[1]:find("env.NightfallRunner",1,true))
local unsupported = Startup.new(123,nil,"")
assert(not unsupported.enabled and not unsupported.available)
local failed = Startup.new(123,function() error("failed") end,"")
assert(failed:depart() and not failed.queued)
print("Auto Execute defaults, disable, duplicate, scope and queue failure tests passed")
