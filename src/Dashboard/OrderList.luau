local UserInputService = game:GetService("UserInputService")

local OrderList = {}

local function button(parent, text, width, right)
	local item = Instance.new("TextButton")
	item.AnchorPoint = Vector2.new(1, 0)
	item.Position = UDim2.new(1, right, 0, 0)
	item.Size = UDim2.fromOffset(width, 30)
	item.BackgroundTransparency = 1
	item.Font = Enum.Font.GothamMedium
	item.TextSize = 14
	item.TextColor3 = Color3.fromRGB(218, 222, 229)
	item.Text = text
	item.Parent = parent
	return item
end

function OrderList.new(parent, maid, onChange)
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.Size = UDim2.fromScale(1, 0)
	root.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	local rows = {}
	local order, labels, drag = {}, {}, nil
	-- The row instances own their input connections and disconnect on destruction.
	local view = {}

	local function move(id, to)
		local from = table.find(order, id)
		if not from then return end
		to = math.clamp(to, 1, #order)
		if from == to then return end
		table.remove(order, from)
		table.insert(order, to, id)
		view:set(order, labels)
		onChange(table.clone(order))
	end

	maid:GiveTask(UserInputService.InputEnded:Connect(function(input)
		if not drag or (input ~= drag.input and input.UserInputType ~= Enum.UserInputType.MouseButton1) then return end
		local current = drag
		drag = nil
		if not root.Visible or not root.Parent.Visible then return end
		local y = input.Position.Y
		if math.abs(current.y - y) < 6 then return end
		local first = rows[order[1]]
		local last = rows[order[#order]]
		if not first or y < first.AbsolutePosition.Y - 12 or y > last.AbsolutePosition.Y + last.AbsoluteSize.Y + 12 then return end
		local closest, distance = 1, math.huge
		for index, id in ipairs(order) do
			local row = rows[id]
			local delta = math.abs(y - row.AbsolutePosition.Y - row.AbsoluteSize.Y / 2)
			if delta < distance then closest, distance = index, delta end
		end
		move(current.id, closest)
	end))

	function view:set(ids, display)
		drag = nil
		for _, row in pairs(rows) do row:Destroy() end
		table.clear(rows)
		order, labels = table.clone(ids), display
		for index, id in ipairs(order) do
			local row = Instance.new("Frame")
			row.Name = "OrderRow"
			row.LayoutOrder = index
			row.Size = UDim2.new(1, 0, 0, 30)
			row.BackgroundColor3 = Color3.fromRGB(40, 44, 52)
			row.BorderSizePixel = 0
			row.Parent = root
			rows[id] = row
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = row
			local rank = Instance.new("TextLabel")
			rank.BackgroundTransparency = 1
			rank.Size = UDim2.fromOffset(29, 30)
			rank.Font = Enum.Font.GothamBold
			rank.TextSize = 12
			rank.TextColor3 = Color3.fromRGB(255, 151, 68)
			rank.Text = tostring(index)
			rank.Parent = row
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromOffset(30, 0)
			label.Size = UDim2.new(1, -112, 1, 0)
			label.Font = Enum.Font.GothamMedium
			label.TextSize = 12
			label.TextColor3 = Color3.fromRGB(243, 245, 249)
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.Text = labels[id] or id
			label.Parent = row
			button(row, "↑", 25, -52).Activated:Connect(function() move(id, index - 1) end)
			button(row, "↓", 25, -27).Activated:Connect(function() move(id, index + 1) end)
			local grip = button(row, "⠿", 27, 0)
			grip.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					drag = { id = id, y = input.Position.Y, input = input }
				end
			end)
		end
	end

	return view
end

return OrderList
