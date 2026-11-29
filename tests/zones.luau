local Zones = require("../src/LiveZones")

local centers = {{X = 0, Z = 0}, {X = 40, Z = 0}, {X = 80, Z = 0}}
local first = {position = {X = 0, Z = 25}}
local outside = {position = {X = 0, Z = 25.1}}
local second = {position = {X = 40, Z = 0}}
local last = {position = {X = 80, Z = 0}}
local overlap = {position = {X = 20, Z = 0}}

local index, targets = Zones.select(centers, 1, {last, outside, second, first, overlap})
assert(index == 1 and #targets == 2 and targets[1] == first and targets[2] == overlap)
index, targets = Zones.select(centers, index, {last, second, overlap})
assert(index == 1 and targets[1] == overlap, "Finish the active zone before moving on")
index, targets = Zones.select(centers, index, {last, second})
assert(index == 2 and targets[1] == second, "Use placement order even when enemies arrive out of order")
index = Zones.select(centers, index, {first, last})
assert(index == 3)
index = Zones.select(centers, index, {first})
assert(index == 1, "Wrap to the first zone after the last clears")
assert(Zones.select(centers, 1, {outside}) == nil)
assert(Zones.select({}, 1, {first}) == nil)
print("Zone queue order, radius boundary, overlap, wraparound and empty route checks passed")
