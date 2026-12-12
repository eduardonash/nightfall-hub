local Targeting=require("../src/LiveTargeting")
do
    local travel={getTravelAreaIds=function()return {"locked","ninja","pirate"} end,
        isWorldReleased=function()return true end,isWorldUnlocked=function(_,area)return area~="locked" end}
    local standing={unclaimed={locked=true,ninja=true,pirate=true}}
    local function find(area)
        return Targeting.giftWorld(standing,travel,{},area)
    end
    assert(find("champion_city")=="ninja")
    assert(find("pirate")=="pirate")
    standing.unclaimed.ninja=nil
    assert(find("ninja")=="pirate")
    standing.unclaimed.pirate=nil
    assert(find("champion_city")==nil)
    standing=nil
    assert(find("champion_city")==nil)
end
assert(Targeting.gift({gift=true},{christmasGifts=true},"overworld"))
assert(not Targeting.gift({gift=true},{christmasGifts=true},"raid"))
assert(not Targeting.gift({gift=true},{christmasGifts=false},"overworld"))
assert(Targeting.less({gift=true},{},{christmasGifts=true},"overworld"))
local map = {a={"one","two"},b={"three"}}
assert(Targeting.destination({"a"},map,"city")=="one")
assert(Targeting.destination({"a","b"},map,"three")=="three")
assert(Targeting.destination({},map,"city")==nil)
assert(Targeting.destination({"locked"},map,"city")==nil)
assert(not Targeting.shouldRetreat(true,nil,30,80))
assert(Targeting.shouldRetreat(false,0,30,80))
assert(Targeting.shouldRetreat(true,45,30,80))
assert(not Targeting.shouldRetreat(true,80,30,80))
assert(Targeting.less({santa=true},{ranged=true},{},"raid"))
assert(Targeting.less({ranged=true},{},{},"defense"))
local settings={raids=false,missions=false,boss=false,enemyCategory="regular",targets={"overworld_mob"},maxLevel=0}
assert(not Targeting.instanceCombat("overworld",settings,true))
assert(Targeting.instanceCombat("stage",settings,true))
assert(Targeting.instanceCombat("raid",settings,true))
assert(not Targeting.instanceCombat("raid",settings,false))
settings.raids=true
assert(Targeting.instanceCombat("raid",settings,false))
assert(not Targeting.instanceCombat("stage",settings,false))
settings.raids=false
settings.missions=true
assert(Targeting.instanceCombat("stage",settings,false))
assert(not Targeting.instanceCombat("raid",settings,false))
settings.missions=false
settings.boss=true
assert(Targeting.instanceCombat("stage",settings,false))
assert(not Targeting.instanceCombat(nil,settings,true))
local boss={special=true,character="mission_boss",level=80}
assert(not Targeting.allowed(boss,settings))
assert(Targeting.allowed(boss,settings,Targeting.instanceCombat("stage",settings,true)))
local near={id=1,character="near",remaining=1,distance=5}
local group={id=2,character="group",remaining=4,distance=30,shiny=true}
settings.preferred={}
assert(Targeting.less(near,group,settings,"overworld"))
settings.biggerGroupsFirst=true
assert(Targeting.less(near,group,settings,"overworld"))
settings.targetingMode="nearest"
assert(not Targeting.less(group,near,settings,"overworld"))
group.distance=near.distance
assert(Targeting.less(group,near,settings,"overworld"))
group.distance=30
settings.targetingMode="highest_hp"
assert(Targeting.less(group,near,settings,"overworld"))
assert(Targeting.less(near,group,settings,"raid"))
near.questTarget=true
assert(Targeting.less(near,group,settings,"overworld"))
near.questTarget=nil
settings.preferred={"near"}
assert(Targeting.less(near,group,settings,"overworld"))
settings.preferred={}
settings.shiny=true
group.remaining=1
near.remaining=5
assert(Targeting.less(group,near,settings,"overworld"))
print("Subplace combat routing and required mission/raid enemy targeting checks passed")
