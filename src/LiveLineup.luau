local Lineup={}
function Lineup.same(a,b)
    if not a or not b or #a ~= #b then return false end
    for index, uid in ipairs(a) do
        if uid ~= b[index] then return false end
    end
    return true
end

function Lineup.withTeam(target, temporary, current, equip, action)
    local previous = current()
    if not previous or #previous == 0 then return false, "Waiting for equipped team" end
    if Lineup.same(previous,target) then return action() end
    previous = table.clone(previous)
    local ok, reason = equip(target)
    if not ok then return false, reason end
    local result = table.pack(pcall(action))
    -- Respect a manual team change made while the chest was opening.
    if temporary and Lineup.same(current(),target) then
        local restored, message = equip(previous)
        if not restored then
            return result[1] and result[2] == true, "Team restore failed: " .. tostring(message), true
        end
    end
    if not result[1] then return false, tostring(result[2]) end
    return table.unpack(result,2,result.n)
end
function Lineup.validate(team, champions, capacity, rules)
    if type(team) ~= "table" or #team == 0 then return nil, "No champions in this team" end
    if not champions or not capacity then return nil, "Waiting for champion data" end
    if #team > capacity then return nil, "Not enough equip slots" end
    local result, seen = {}, {}
    for _, uid in ipairs(team) do
        if not champions[uid] then return nil, "A saved champion is missing" end
        if seen[uid] then return nil, "Duplicate champion in saved team" end
        seen[uid] = true
        table.insert(result, uid)
    end
    if rules.teamBlock(champions, result) then return nil, "Team blocked by game rules" end
    return result
end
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
