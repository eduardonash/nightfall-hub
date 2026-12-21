local Lineup={}
function Lineup.forQuest(champions,equipped,candidate,slots,rules)
    local team=table.clone(equipped)
    if #team>=slots then table.remove(team)end
    table.insert(team,candidate)
    if not rules.teamBlock(champions,team) then return team end
    local preferred={candidate}
    for _,uid in ipairs(equipped)do if uid~=candidate then table.insert(preferred,uid)end end
    team=rules.legalLineup(champions,preferred)
    while #team>slots do table.remove(team)end
    if table.find(team,candidate) and not rules.teamBlock(champions,team) then return team end
    return nil
end
return Lineup
