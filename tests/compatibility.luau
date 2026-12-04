local Plan=require('../src/LiveLineup')
local champions={a={id='cosmic',limited=true},b={id='cosmic',limited=true},c={id='normal'},d={id='other'}}
local rules={}
function rules.teamBlock(all,team)
 local seen={}
 for _,uid in ipairs(team)do local c=all[uid];if not c then return 'missing' end;if c.limited and seen[c.id] then return 'duplicate' end;seen[c.id]=true end
 return nil
end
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
print('Dynamic summon settings and native-rule lineup planning checks passed')
