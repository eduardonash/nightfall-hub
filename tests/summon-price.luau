local Price=require("../src/Dashboard/SummonPrice")
local rules={}
function rules.price(b,c)
    if c==b.pullCurrency then return b end
    if b.alternatePrice and c==b.alternatePrice.pullCurrency then return b.alternatePrice end
end
function rules.pullCost(p,vip,n) return p.pullCost*n*(vip and 0.9 or 1) end
local standard={pullCurrency="gems",pullCost=50}
local holiday=table.clone(standard)
holiday.alternatePrice={pullCurrency="candy_cane",pullCost=20}
local v={banner="holiday",pulls=2,summonBudget=100}
local both={gems=100,candy_cane=40}
local function quote(items,spent,vip,b)
    return Price.quote(rules,b or holiday,v,vip,items,spent or 0)
end
assert(not quote(both))
v.holidayCurrency="choose"
assert(not quote(both))
v.holidayCurrency="candy_cane"
local p=quote(both)
assert(p.currency=="candy_cane" and p.cost==40)
assert(not quote({gems=1000,candy_cane=39}))
assert(not quote(both,61))
assert(quote(both,60))
assert(quote(both,0,true).cost==36)
assert(not quote(both,0,false,standard))
v.holidayCurrency="gems"
assert(not quote({gems=99,candy_cane=1000}))
assert(quote(both).cost==100 and quote(both).currency=="gems")
v.banner="alien"
v.holidayCurrency="candy_cane"
assert(quote(both,0,false,standard).currency=="gems")
