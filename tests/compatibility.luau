local Plan=require('../src/LiveLineup')
do
 local team={"original"}
 local function read()return team end
 local function equip(ids)team=ids;return true end
 local function open()assert(team[1]=="chest");return true end
 assert(Plan.withTeam({"chest"},true,read,equip,open))
 assert(team[1]=="original")
 assert(not Plan.withTeam({"chest"},true,read,equip,function()error("expired")end))
 assert(team[1]=="original")
 assert(not Plan.withTeam({"chest"},true,read,function()return false end,open))
 assert(Plan.withTeam({"raid"},false,read,equip,function()return team[1]=="raid" end))
 assert(team[1]=="raid")
 assert(Plan.withTeam({"chest"},true,read,equip,function()team={"manual"};return true end))
 assert(team[1]=="manual")
end
local champions={a={id='cosmic',limited=true},b={id='cosmic',limited=true},c={id='normal'},d={id='other'}}
local rules={}
function rules.teamBlock(all,team)
 local seen={}
 for _,uid in ipairs(team)do local c=all[uid];if not c then return 'missing' end;if c.limited and seen[c.id] then return 'duplicate' end;seen[c.id]=true end
 return nil
end
assert(Plan.validate({"a","c"},champions,2,rules)[2]=="c")
assert(not Plan.validate({"a","a"},champions,2,rules))
assert(not Plan.validate({"a","b"},champions,2,rules))
assert(not Plan.validate({"missing"},champions,2,rules))
assert(not Plan.validate({"a","c"},champions,1,rules))
function rules.legalLineup(all,team)
 local legal={}
 for _,uid in ipairs(team)do table.insert(legal,uid);if rules.teamBlock(all,legal)then table.remove(legal)end end
 return legal
end
local ordinary=Plan.forQuest(champions,{'a','c'},'d',2,rules)
assert(ordinary[1]=='a' and ordinary[2]=='d')
local replaced=Plan.forQuest(champions,{'a','c'},'b',2,rules)
assert(replaced[1]=='b' and replaced[2]=='c' and not rules.teamBlock(champions,replaced))
assert(Plan.forQuest(champions,{'a'},'missing',2,rules)==nil)
local single=Plan.forQuest(champions,{'a'},'b',1,rules)
assert(#single==1 and single[1]=='b')
local Settings=require('../src/Dashboard/Settings')
local Pages=require('../src/Dashboard/Pages')
local prefs=Settings.new(Pages)
prefs.fields.pulls.max=30
prefs.values={}
assert(prefs:set('pulls',25,{}) and prefs.values.pulls==25)
prefs.fields.pulls.max=10
assert(prefs:set('pulls',25,{}) and prefs.values.pulls==10)
prefs:restore({fpsCap=50}, {}, {})
assert(prefs.values.limitFPS and prefs.values.fpsCap==50)
prefs:restore({fpsCap=50,limitFPS=false}, {}, {})
assert(not prefs.values.limitFPS and prefs.values.fpsCap==50)
prefs:restore({fpsCap=0}, {}, {})
assert(not prefs.values.limitFPS and prefs.values.fpsCap==30)
prefs:restore({blackOverlay=true}, {}, {})
assert(prefs.values.blackScreen)
prefs:restore({disable3D=true}, {}, {})
assert(prefs.values.blackScreen)
prefs:restore({blackScreen=false, blackOverlay=true, disable3D=true}, {}, {})
assert(not prefs.values.blackScreen)
assert(not prefs.values.biggerGroupsFirst and not prefs.values.waitForTeam and not prefs.values.raidWaitForTeam)
prefs:restore({biggerGroupsFirst=true,waitForTeam=true}, {}, {})
assert(prefs.values.biggerGroupsFirst and prefs.values.waitForTeam and not prefs.values.raidWaitForTeam)
local resources = {statsResources={{id="gems"},{id="gold"},{id="raid_medal"}}}
prefs:restore({}, resources, {})
assert(prefs.values.mobileSafe==nil and table.concat(prefs.values.statsResources, ",") == "gems,gold")
prefs:restore({
	mobileSafe=true, statsResources={"raid_medal"}, showTracker=false, statsWebhook=true,
	statsInterval=600, webhook=true, rareSummons=false,
}, resources, {})
assert(prefs.values.mobileSafe==nil and table.concat(prefs.values.statsResources, ",") == "raid_medal")
assert(not prefs.values.showTracker and prefs.values.statsWebhook and prefs.values.statsInterval==600)
assert(prefs.values.webhook and not prefs.values.rareSummons)
local groups = {}
for _, page in ipairs(Pages) do
	for _, section in ipairs(page.sections) do
		for _, field in ipairs(section[3]) do groups[field.id] = {page.name, section[1]} end
	end
end
assert(groups.mobileSafe == nil)
assert(table.concat(groups.statsResources, "/") == "Webhook/Session Stats")
assert(groups.testWebhook[2] == "Discord Connection" and groups.sendStats[2] == "Stats Reports")
assert(groups.runResults[2] == "Event Alerts")
assert(prefs.values.shopQuantity == 1)
prefs.fields.shopQuantity.max = 25
prefs:restore({shopQuantity=18}, resources, {})
assert(prefs.values.shopQuantity == 18)
assert(prefs:set("shopQuantity", 50, resources) and prefs.values.shopQuantity == 25)
assert(groups.shopQuantity[1] == "Shops")
assert(prefs.values.rerollDelay == 1)
prefs:restore({rerollDelay=0.1}, resources, {})
assert(prefs.values.rerollDelay == 0.1)
assert(prefs:set("rerollDelay", 0.17, resources) and prefs.values.rerollDelay == 0.15)
assert(prefs:set("rerollDelay", 0, resources) and prefs.values.rerollDelay == 0.1)
assert(prefs:set("rerollDelay", 50, resources) and prefs.values.rerollDelay == 5)
assert(prefs.values.shopDelay == 0.25)
assert(prefs:set("shopDelay", 0.15, resources) and prefs.values.shopDelay == 0.15)
assert(prefs:set("shopDelay", 0.01, resources) and prefs.values.shopDelay == 0.1)
print('Dynamic summon settings and native-rule lineup planning checks passed')
