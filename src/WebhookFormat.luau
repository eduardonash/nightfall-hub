local Format = {}

local icons = {gold = "🪙", gems = "💎", raid_medal = "🏅"}

local function number(value)
    return (string.format("%.0f", tonumber(value) or 0):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function duration(value)
    local elapsed = math.max(0, math.floor(tonumber(value) or 0))
    return string.format("%02d:%02d:%02d", elapsed // 3600, elapsed // 60 % 60, elapsed % 60)
end

local function nameWithIcon(id, name)
    return (icons[id] and icons[id] .. " " or "") .. (name or tostring(id))
end

function Format.embed(kind, data, info)
    local embed = {color = 0xC99451, footer = {text = "Nightfall Hub · Anime Champions X"}}
    if kind == "stats" then
        embed.title = "Session Stats"
        embed.description = "Session time **" .. duration(data.elapsedSeconds) .. "**"
        local fields = {}
        for index, resource in ipairs(data.resources or {}) do
            if index > 18 then
                table.insert(fields, {name = "More materials", value = string.format("%d more in the hub tracker", #data.resources - index + 1)})
                break
            end
            table.insert(fields, {
                name = nameWithIcon(resource.id, resource.name),
                value = string.format("**%s** balance · **+%s** this session · **~%s/hr**",
                    number(resource.balance), number(resource.earned), number(resource.perHour)),
            })
        end
        if #fields > 0 then embed.fields = fields
        else embed.description ..= "\nChoose Tracked Materials in Farm → Performance." end
    elseif kind == "run" then
        local mode = ({raid = "Raid", stage = "Mission", defense = "Defense"})[data.gamemodeId] or "Run"
        embed.title = mode .. (({victory = " completed", defeat = " lost"})[data.status] or " ended")
        if data.status == "defeat" then embed.color = 0xC26464 end
        local activity = info.activity(data)
        local details = {}
        if activity then table.insert(details, activity) end
        if type(data.clearTimeSeconds) == "number" then table.insert(details, "Duration **" .. duration(data.clearTimeSeconds) .. "**") end
        if #details > 0 then embed.description = table.concat(details, " · ") end
        local totals, order = {}, {}
        for _, reward in ipairs(data.rewards or {}) do
            if type(reward.amount) == "number" and reward.amount > 0 then
                local id = reward.itemId or reward.kind or "Reward"
                if not totals[id] then table.insert(order, id) end
                totals[id] = (totals[id] or 0) + reward.amount
            end
        end
        local lines = {}
        for index, id in ipairs(order) do
            if index > 10 then table.insert(lines, string.format("+%d more", #order - index + 1)); break end
            table.insert(lines, nameWithIcon(id, info.item(id)) .. " · **+" .. number(totals[id]) .. "**")
        end
        embed.fields = {{name = "Rewards", value = #lines > 0 and table.concat(lines, "\n") or "None recorded"}}
    elseif kind == "summon" then
        embed.title = "Rare Summons"
        local lines = {}
        for _, champion in ipairs(data) do
            local label, rarity = info.champion(champion)
            if label then
                if #lines == 10 then table.insert(lines, "More summons in-game"); break end
                table.insert(lines, "**" .. label .. "** · " .. rarity .. (champion.shiny and " · Shiny" or ""))
            end
        end
        if #lines == 0 then return nil end
        embed.description = table.concat(lines, "\n")
    elseif kind == "test" then
        embed.title = "Webhook Test"
        embed.description = "Nightfall Hub is connected."
    else
        return nil
    end
    return embed
end

return Format
