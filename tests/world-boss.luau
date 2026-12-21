local B=require("../src/Dashboard/WorldBoss")
local v={boss=true,bossRepeat=true,bossChoice="ant",bossReady=true}
local bosses={ant={level=50}}
local gates={forBossGate=function(id)return {id=id.."_gate"} end}
local function choose(area,cleared,repaired,level)
    return B.select(v,area,bosses,{ant=cleared},{ant_gate=repaired},gates,function(min)return level>=min end)
end
assert(choose("champion_city",true,true,67)=="ant")
assert(not choose("champion_city",true,false,67))
assert(not choose("champion_city",true,true,49))
assert(B.vote(v,"stage","ant",false)=="retry")
assert(B.vote(v,"stage","ant",true)=="lobby")
assert(not B.vote(v,"stage","city",false))
assert(not B.vote(v,"raid","ant",false))
v.bossChoice=""
assert(not choose("ant",true,true,60))
v.bossChoice="ant"
v.bossRepeat=false
assert(not B.vote(v,"stage","ant",false))
assert(not choose("ant",true,true,60))
assert(choose("ant",false,true,60)=="ant")
v.bossRepeat=true
v.boss=false
assert(not B.vote(v,"stage","ant",false))
