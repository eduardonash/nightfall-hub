local WorldBoss={}

function WorldBoss.select(v,world,bosses,cleared,repaired,repairs,ready)
    local id=v.bossRepeat and v.bossChoice or world
    local boss=bosses[id]
    if not boss then return nil,v.bossRepeat and "Choose a boss to repeat" or "Go to a world with a boss gate" end
    if not v.bossRepeat and cleared[id] then return nil,"Boss cleared. Enable Repeat Cleared Boss to run it again." end
    local repair=repairs.forBossGate(id)
    if not repair or not repaired[repair.id] then return nil,"Repair the selected boss gate first" end
    if v.bossReady and not ready(boss.level) then return nil,"All equipped champions need level "..boss.level end
    return id
end

function WorldBoss.vote(v,mode,world,blocked)
    if not v.boss or not v.bossRepeat or mode~="stage" or not world or world~=v.bossChoice then return end
    return blocked and "lobby" or "retry"
end
return WorldBoss
