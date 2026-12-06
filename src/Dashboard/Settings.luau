local Settings = {}

Settings.activities = { "Missions", "Raid", "World Boss", "Chests", "Quest Items", "Auto Summon", "Auto Farm" }
local mobileSafe = {
	id = "mobileSafe", kind = "Toggle", name = "Mobile Safe Mode", default = true,
	info = "Uses mobile-compatible graphics controls. An enabled FPS limit still applies.",
}

function Settings.order(value, allowed)
	local result, seen = {}, {}
	if type(value) == "table" then
		for _, id in ipairs(value) do
			if table.find(allowed, id) and not seen[id] then
				seen[id] = true
				table.insert(result, id)
			end
		end
	end
	for _, id in ipairs(allowed) do
		if not seen[id] then table.insert(result, id) end
	end
	return result
end

function Settings.new(pages)
	local self = { fields = { mobileSafe = mobileSafe }, values = {} }
	for _, page in ipairs(pages) do
		for _, section in ipairs(page.sections) do
			for _, field in ipairs(section[3]) do
				if field.default ~= nil then self.fields[field.id] = field end
			end
		end
	end
	return setmetatable(self, { __index = Settings })
end

local function canonical(items, id)
	for _, option in ipairs(items) do
		if option.id == id or option.aliases and table.find(option.aliases, id) then return option.id end
	end
	return nil
end

local function normalize(field, value, catalogs)
	local kind = field.kind
	if kind == "Dropdown" then
		local items = catalogs[field.catalog] or {}
		if not field.multi then return canonical(items, value) or "" end
		local result = {}
		if type(value) == "table" then
			for _, id in ipairs(value) do
				if field.catalog == "rarities" and type(id) == "string" then
					for _, option in ipairs(items) do
						if string.lower(option.id) == string.lower(id) then id = option.id; break end
					end
				end
				id = canonical(items, id)
				if id and not table.find(result, id) then table.insert(result, id) end
			end
		end
		return result
	elseif kind == "Toggle" then
		if type(value) == "boolean" then return value end
	elseif kind == "Slider" then
		if type(value) == "number" and value == value then
			local scale = 1 / (field.step or 1)
			return math.clamp(math.round(math.clamp(value, field.min, field.max) * scale) / scale, field.min, field.max)
		end
	elseif field.id == "keepGold" then
		local amount = tonumber(value)
		if amount and amount >= 0 and amount <= 1000000000 then return tostring(math.floor(amount)) end
	elseif type(value) == "string" and #value <= 20 and value:match("^%d*$") then
		return value
	end
	return field.default
end

function Settings:restore(input, catalogs, cardIds)
	local values = {}
	for id, field in pairs(self.fields) do
		local value = input[id]
		if id == "blackScreen" and value == nil then value = input.blackOverlay == true or input.disable3D == true end
		if id == "limitFPS" and value == nil then value = type(input.fpsCap) == "number" and input.fpsCap > 0 end
		if id == "fpsCap" and value == 0 then value = field.default end
		if value == nil then value = field.default end
		values[id] = normalize(field, value, catalogs)
	end
	if values.returnAt <= values.retreatBelow then values.returnAt = values.retreatBelow + 1 end
	values.priority = Settings.order(input.priority, Settings.activities)
	values.cards = Settings.order(input.cards, cardIds)
	self.values = values
end

function Settings:set(id, value, catalogs)
	local field = self.fields[id]
	local checked = normalize(field, value, catalogs)
	if (id == "returnAt" and checked <= self.values.retreatBelow)
		or (id == "retreatBelow" and checked >= self.values.returnAt) then
		return false, "Return HP must exceed retreat HP."
	end
	self.values[id] = checked
	return true
end

return Settings
