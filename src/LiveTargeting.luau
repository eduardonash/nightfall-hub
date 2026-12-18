local Targeting = {}

function Targeting.giftWorld(standing, travel, cleared, current)
    local available = standing and standing.unclaimed
    if type(available) ~= "table" then return nil end
    if available[current] then return current end
    if not cleared then return nil end
    for _, area in ipairs(travel.getTravelAreaIds()) do
        if available[area] and travel.isWorldReleased(area) and travel.isWorldUnlocked(cleared,area) then
            return area
        end
    end
end

function Targeting.destination(selected, locations, current)
    local first
    for _, id in ipairs(selected) do
        for _, area in ipairs(locations[id] or {}) do
            if area == current then return current end
            first = first or area
        end
    end
    return first
end

function Targeting.shouldRetreat(active, hp, low, high)
    if not hp then return false end
    if active then return hp < math.max(low + 1, high) end
    return hp <= low
end

Targeting.modes = {
    { id = "nearest", label = "Nearest" },
    { id = "highest_hp", label = "Highest HP" },
    { id = "lowest_hp", label = "Lowest HP" },
    { id = "highest_level", label = "Highest Level" },
    { id = "lowest_level", label = "Lowest Level" },
}

Targeting.categories = {
    { id = "regular", label = "Regular Only" },
    { id = "special", label = "Bosses / Objectives Only" },
    { id = "all", label = "All Enemies" },
}

function Targeting.isSpecial(definition, championRank, overworldBoss)
    return overworldBoss or definition.object == true or definition.class == "Boss"
        or type(definition.enemyRank) == "number" and definition.enemyRank >= championRank
end

local metrics = {
    highest_hp = { field = "health", descending = true },
    lowest_hp = { field = "health", descending = false },
    highest_level = { field = "level", descending = true },
    lowest_level = { field = "level", descending = false },
}

function Targeting.groupEnemies(items)
    local groups = {}
    for _, item in ipairs(items) do
        local group = groups[item.label]
        if not group then
            group = { id = item.id, label = item.label, aliases = {} }
            groups[item.label] = group
        end
        if not table.find(group.aliases, item.id) then table.insert(group.aliases, item.id) end
    end
    local result = {}
    for _, group in pairs(groups) do
        table.sort(group.aliases)
        group.id = group.aliases[1]
        table.insert(result, group)
    end
    table.sort(result, function(a, b) return a.label < b.label end)
    return result
end

function Targeting.instanceCombat(mode,settings,farming)
    if mode=="raid" then return farming or settings.raids end
    if mode=="stage" then return farming or settings.missions or settings.boss end
    if mode=="defense" then return farming or settings.defense==true end
    return mode=="tower" and farming or false
end

function Targeting.allowed(enemy, settings, ignoreSelection)
    if not ignoreSelection then
        local category = settings.enemyCategory or "regular"
        if category == "regular" and enemy.special then return false end
        if category == "special" and not enemy.special then return false end
    end
    local selected = ignoreSelection or #settings.targets == 0 or table.find(settings.targets, enemy.selectionId or enemy.character) ~= nil
    local withinLevel = settings.maxLevel == 0 or enemy.level ~= nil and enemy.level <= settings.maxLevel
    return selected and withinLevel
end

function Targeting.gift(enemy, settings, mode)
    return mode == "overworld" and settings.christmasGifts == true and enemy.gift == true
end

function Targeting.less(a, b, settings, mode)
    if Targeting.gift(a,settings,mode) ~= Targeting.gift(b,settings,mode) then
        return Targeting.gift(a,settings,mode)
    end
    if mode=="overworld" and settings.biggerGroupsFirst and a.remaining~=b.remaining then
        return a.remaining>b.remaining
    end
    if mode == "raid" or mode == "defense" or mode == "tower" then
        if (a.santa == true) ~= (b.santa == true) then return a.santa == true end
        if (a.ranged == true) ~= (b.ranged == true) then return a.ranged == true end
    end
    if settings.raidBossFirst and mode == "raid" and a.boss ~= b.boss then return a.boss end
    if a.questTarget ~= b.questTarget then return a.questTarget end
    local ap = table.find(settings.preferred, a.selectionId or a.character) or math.huge
    local bp = table.find(settings.preferred, b.selectionId or b.character) or math.huge
    if ap ~= bp then return ap < bp end
    if settings.shiny and a.shiny ~= b.shiny then return a.shiny end
    local metric = metrics[settings.targetingMode]
    if metric then
        local av, bv = a[metric.field], b[metric.field]
        if type(av) == "number" and type(bv) == "number" and av ~= bv then
            if metric.descending then return av > bv end
            return av < bv
        end
    end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return a.id < b.id
end

-- Finish the current group even as its live count drops. Gifts still preempt it.
function Targeting.pick(best, candidate, target, settings, mode)
    if candidate.remaining<=0 then return best end
    if not best then return candidate end
    if mode=="defense" and settings.defense and candidate.toCrystal and best.toCrystal then
        local chest = candidate.character=="defense_gem_chest"
        if chest ~= (best.character=="defense_gem_chest") then return chest and best or candidate end
        -- Keep the engaged group unless another lane is meaningfully closer.
        local a=candidate.toCrystal-(candidate.id==target and 24 or 0)
        local b=best.toCrystal-(best.id==target and 24 or 0)
        if a~=b then return a<b and candidate or best end
    end
    if Targeting.gift(best,settings,mode)==Targeting.gift(candidate,settings,mode) then
        if best.id==target then return best end
        if candidate.id==target then return candidate end
    end
    if Targeting.less(candidate,best,settings,mode) then return candidate end
    return best
end

-- Spawn metadata is a travel hint only. Combat always requires a live pack.
function Targeting.nextSpawn(markers, config, origin, settings, aliases, visited, now)
    if settings.enemyCategory == "special" then return end
    local best, bestSize, bestDistance
    for _, marker in ipairs(markers) do
        local tier = marker.Name
        local variants = config.packs[tier]
        local variant = variants and variants[marker:GetAttribute("PackVariant")]
        local ids = variant and variant.characterIds
        local level = config.levels[tier]
        if not ids or #ids == 0 or (visited[marker] or 0) > now then continue end
        if settings.maxLevel > 0 and (not level or level > settings.maxLevel) then continue end
        local distance = (marker.Position - origin).Magnitude
        if distance < config.enemyDrawDistance * 0.75 then
            visited[marker] = now + 20
            continue
        end
        if #settings.targets > 0 then
            local matches = false
            for _, id in ipairs(ids) do
                if table.find(settings.targets, aliases[id] or id) then matches = true break end
            end
            if not matches then continue end
        end
        local size = settings.biggerGroupsFirst and #ids or 0
        if not best or size > bestSize or size == bestSize and distance < bestDistance then
            best, bestSize, bestDistance = marker, size, distance
        end
    end
    if best then visited[best] = now + 20 end
    return best
end

return Targeting
