local Targeting=require("../src/LiveTargeting")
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
print("Subplace combat routing and required mission/raid enemy targeting checks passed")
