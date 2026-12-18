local D=require("../src/Dashboard/Defense")
local T=require("../src/LiveTargeting")
local Startup=require("../src/Dashboard/AutoExecute")
local v={defense=true,defenseCards=true,defensePreferred="might",defenseWaves=true,defenseRetry=true}
local offer={wave=5,runId="abc",choices={"fortitude","quickcast","might"}}
assert(T.instanceCombat("defense",v,false))
assert(D.card(offer,"quickcast")=="quickcast")
assert(D.card(offer,"frenzy")=="might")
local act,id=D.action(v,5,offer,100,101,nil,true)
assert(act=="card" and id=="might")
v.defenseCards=false
assert(not D.action(v,5,offer,100,101))
offer.chosen="might"
assert(not D.action(v,5,offer,100,99))
assert(not D.action(v,5,offer,100,101,nil,true))
assert(D.action(v,5,offer,100,100)=="wave")
assert(D.action(v,5,offer,100,100,"defeat")=="retry")
assert(D.action(v,5,nil,nil,100,"victory")=="retry")
v.defenseRetry=false
assert(not D.action(v,5,offer,100,101,"defeat"))
local a={id=1,character="boss",toCrystal=200,remaining=1}
local b={id=2,character="mob",toCrystal=60,remaining=1}
local c={id=3,character="defense_gem_chest",toCrystal=10,remaining=1}
assert(T.pick(a,b,1,v,"defense")==b)
assert(T.pick(c,b,3,v,"defense")==b)
assert(T.pick(b,c,3,v,"defense")==b)
a.toCrystal=72
assert(T.pick(b,a,1,v,"defense")==a)
local queued
local startup=Startup.new(123,function(s)queued=s end,"print('hub')")
startup:depart(D.resume(v))
assert(queued:find('hub.audit().mode=="defense"',1,true))
assert(queued:find('hub.setOption("defenseRetry",false)',1,true))
v.defense=false
assert(D.resume(v)=="")
assert(not D.action(v,5,nil,100,101))
assert(not T.instanceCombat("defense",v,false))
assert(D.settle(41,10,10,8)==10.15)
assert(D.settle(200,10,10,9.3)==10.3)
assert(D.settle(200,10,10,9.9)==10.4)
assert(not D.settle(40,10,10,8))
assert(not D.settle(200,10,10.16,8))
