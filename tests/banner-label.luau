local label = require("../src/Dashboard/BannerLabel")
local function lookup(id)
    assert(id ~= nil)
    if id == 1 then return {displayName = "City"} end
end
assert(label("missing", nil, lookup) == nil)
assert(label("event", {displayName = "Seasonal"}, lookup) == "Seasonal")
assert(label("special", {world = 2}, lookup) == "special · 2")
assert(label("normal", {displayName = "Basic", world = 1}, lookup) == "Basic · City")
