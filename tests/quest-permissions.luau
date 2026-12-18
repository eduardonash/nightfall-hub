local Policy=require("../src/Dashboard/QuestPolicy")
local Settings=require("../src/Dashboard/Settings")
local Pages=require("../src/Dashboard/Pages")
local settings=Settings.new(Pages)
local catalogs={champions={{id="copy1"},{id="copy2"}},fruits={{id="basic"},{id="cursed"}}}
settings:restore({questTasks=true,fruits={"cursed"},levelChampions={"copy2"}},catalogs,{})
local v=settings.values
local team={"copy1","copy2"}
assert(Policy.collect(v) and not Policy.canEquip(v) and not v.questFeed)
assert(not Policy.canFeed(v,"copy2",team,"cursed"))
v.questFeed=true
v.questChampion="copy1"
assert(not Policy.canFeed(v,"copy1",team,"cursed"))
v.questFruits={"basic"}
assert(not Policy.canFeed(v,"copy1",team,"cursed"))
assert(not Policy.canFeed(v,"copy2",team,"basic"))
assert(not Policy.canFeed(v,"copy1",{"copy2"},"basic"))
assert(Policy.canFeed(v,"copy1",team,"basic"))
v.questEquip=true
assert(Policy.canEquip(v))
v.questTasks=false
assert(not Policy.canEquip(v) and not Policy.collect(v) and not Policy.canFeed(v,"copy1",team,"basic"))
v.questTasks=true
settings:restore(v,{champions={{id="copy2"}},fruits=catalogs.fruits},{})
assert(settings.values.questChampion=="")
assert(not Policy.canFeed(settings.values,"copy2",team,"basic"))
local calls=0
local function attempt()
    return Policy.feedOnce(v,"copy1",team,"basic",function() v.questFeed=false end,function(uid,items)
        calls+=1
        assert(not v.questFeed and uid=="copy1" and items.basic==1 and not items.cursed)
        error("lost response")
    end)
end
local ok,reason=pcall(attempt)
assert(not ok and string.find(reason,"lost response"))
assert(not attempt() and calls==1)
