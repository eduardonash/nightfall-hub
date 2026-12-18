local Model = require("../src/LiveStatsModel")
local tracker = Model.new({gold = 1000, gems = 500}, 100)
tracker:sample({gold = 1100, gems = 550, raid_medal = 4})
tracker:sample({gold = 600, gems = 50})
tracker:sample({gold = 650, gems = 50, raid_medal = 1})
tracker:sample({gold = 650, gems = 50, raid_medal = 1})
local report = tracker:snapshot({"gold", "gems", "raid_medal"}, 1900)
local gold, gems, medals = table.unpack(report.resources)
assert(gold.balance == 650 and gold.net == -350 and gold.earned == 150 and gold.perHour == 300)
assert(gems.balance == 50 and gems.net == -450 and gems.earned == 50 and gems.perHour == 100)
assert(medals.balance == 1 and medals.earned == 5 and medals.perHour == 10)
tracker:reset(1900)
assert(tracker:snapshot({"gold"}, 1900).resources[1].balance == 650)
tracker:sample({gold = 500})
local spent = tracker:snapshot({"gold"}, 2200).resources[1]
assert(spent.balance == 500 and spent.earned == 0 and spent.perHour == 0)
tracker:sample({gold = 530})
assert(tracker:snapshot({"gold"}, 2500).resources[1].perHour == 180)
print("Session stats checks passed for spending, replenishment, zero balances and reset")

local model=Model.new({gems=0},0)
local ids={"gold","gems"}
local display={resources={}}
local balances={gems=0}
local original=model.current
local first=model:snapshot(ids,0,display).resources[2]
for i=1,86400 do
    balances.gems=i
    model:sample(balances)
    local row=model:snapshot(ids,i,display).resources[2]
    assert(row==first and row.earned==i and model.current==original)
end
local report=model:snapshot(ids,86400)
model:snapshot({"gold"},86401,display)
assert(#display.resources==1 and report.resources[2].earned==86400)
print("86400 Hub samples reused buffers and kept reports independent")
