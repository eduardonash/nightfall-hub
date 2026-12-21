local A=require("../src/Dashboard/AutoExecute")
local Settings=require("../src/Dashboard/Settings")
local Pages=require("../src/Dashboard/Pages")
local catalogs={bosses={{id="ant"}},banners={{id="holiday"}},holidayCurrencies={{id="candy_cane"}}}
local v={boss=true,bossRepeat=true,bossChoice="ant",bossReady=false,farm=true,blackScreen=true,
    summon=true,banner="holiday",holidayCurrency="candy_cane",summonBudget=5000,webhookAddress="secret"}
for hop=1,3 do
    local saved=A.snapshot(v,{},1700)
    assert(saved.values.webhookAddress==nil and saved.summonSpent==1700)
    local fresh=Settings.new(Pages)
    fresh:restore(saved.values,catalogs,{})
    v=fresh.values
    assert(v.boss and v.bossRepeat and v.bossChoice=="ant" and not v.bossReady)
    assert(v.farm and v.blackScreen and v.summon and v.banner=="holiday")
    assert(v.holidayCurrency=="candy_cane" and v.summonBudget==5000)
end
local fresh=Settings.new(Pages)
fresh:restore({},{},{})
assert(#fresh.values.targets==0)
fresh:restore({},catalogs,{})
assert(not fresh.values.boss and not fresh.values.summon and not fresh.values.farm)
assert(not fresh.fields.chestTeamSlot and not fresh.fields.raidTeamSlot and not fresh.fields.summonTeamSlot)
