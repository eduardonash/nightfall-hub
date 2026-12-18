local T = require("../src/LiveTargeting")
local function marker(tier, distance)
    local point = setmetatable({}, {__sub = function() return {Magnitude = distance} end})
    return {Name=tier, Position=point, GetAttribute=function() return 1 end}
end
local close, small, big = marker("weak",100), marker("weak",450), marker("elite",1640)
local markers = {close, small, big, marker("unknown",600)}
local config = {enemyDrawDistance=320, levels={weak=51,elite=59}, packs={
    weak={{characterIds={"runner"}}}, elite={{characterIds={"runner","bandit","outlaw","runner"}}}
}}
local options = {targets={}, maxLevel=0, biggerGroupsFirst=true}
local visited = {}
local function pick(time)
    return T.nextSpawn(markers,config,{},options,{outlaw="alias"},visited,time)
end
assert(pick(1)==big)
assert(pick(2)==small)
assert(pick(3)==nil)
options.biggerGroupsFirst=false
assert(pick(24)==small)
options.targets={"alias"}
assert(pick(25)==big)
options.maxLevel=54
assert(pick(50)==nil)
options.maxLevel=0
options.enemyCategory="special"
assert(pick(51)==nil)
assert(T.instanceCombat("tower",options,true))
