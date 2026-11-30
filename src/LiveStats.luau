local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Fusion = require(game.ReplicatedStorage.Packages.Fusion)
local Data = require(game.ReplicatedStorage.Client.services.ClientDataService).Fusion
local Items = require(game.ReplicatedStorage.Shared.ItemDefs)
local Stats = {}
local panelWidth, cardHeight, gap, headerHeight = 336, 98, 8, 42
local muted = Color3.fromRGB(163, 172, 188)
local accent = Color3.fromRGB(255, 179, 91)

local function compact(value)
    local magnitude = math.abs(value)
    if magnitude >= 1000000 then return string.format("%.1fm", value / 1000000) end
    if magnitude >= 1000 then return string.format("%.1fk", value / 1000) end
    return tostring(math.round(value))
end

local function label(parent, text, position, size, alignment)
    local item = Instance.new("TextLabel")
    item.BackgroundTransparency = 1
    item.Font = Enum.Font.Gotham
    item.TextSize = 12
    item.TextColor3 = Color3.fromRGB(231, 234, 239)
    item.TextXAlignment = alignment or Enum.TextXAlignment.Left
    item.TextTruncate = Enum.TextTruncate.AtEnd
    item.Position, item.Size, item.Text = position, size, text
    item.Parent = parent
    return item
end

function Stats.new(state, settings, Model, webhook)
    local self = { model = nil, nextSample = 0, lastReport = os.clock(), reportSequence = 0 }
    local connections, rows = {}, {}
    local gui = Instance.new("ScreenGui")
    gui.Name = "AnimeSessionStats"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 80
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
    local backdrop = Instance.new("Frame")
    backdrop.Name = "BlackScreen"
    backdrop.Size = UDim2.fromScale(1, 1)
    backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
    backdrop.BorderSizePixel = 0
    backdrop.Active = true
    backdrop.Visible = false
    backdrop.Parent = gui
    local panel = Instance.new("Frame")
    panel.Name = "Tracker"
    panel.Position = UDim2.fromOffset(18, 90)
    panel.Size = UDim2.fromOffset(panelWidth, headerHeight + cardHeight + 12)
    panel.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
    panel.BorderSizePixel = 0
    panel.ZIndex = 2
    panel.Parent = gui
    local scale = Instance.new("UIScale")
    scale.Parent = panel
    local showGame = Instance.new("TextButton")
    showGame.Name = "ShowGame"
    showGame.AnchorPoint = Vector2.new(1, 0)
    showGame.Position = UDim2.new(1, -16, 0, 50)
    showGame.Size = UDim2.fromOffset(120, 36)
    showGame.Text = "Show Game"
    showGame.Font = Enum.Font.GothamMedium
    showGame.TextSize = 14
    showGame.TextColor3 = Color3.fromRGB(231, 234, 239)
    showGame.BackgroundColor3 = Color3.fromRGB(31, 34, 40)
    showGame.ZIndex = 3
    showGame.Visible = false
    showGame.Parent = gui
    local buttonCorner = Instance.new("UICorner")
    buttonCorner.CornerRadius = UDim.new(0, 8)
    buttonCorner.Parent = showGame
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = panel
    local border = Instance.new("UIStroke")
    border.Color = Color3.fromRGB(76, 81, 91)
    border.Thickness = 1
    border.Parent = panel
    local title = label(panel, "Session Stats", UDim2.fromOffset(12, 0), UDim2.new(1, -24, 0, headerHeight))
    title.Font = Enum.Font.GothamBold
    title.TextSize = 14
    title.Active = true
    local timer = label(panel, "00:00:00", UDim2.new(1, -112, 0, 0), UDim2.fromOffset(100, headerHeight), Enum.TextXAlignment.Right)
    timer.TextColor3 = muted
    local scroll = Instance.new("ScrollingFrame")
    scroll.Position = UDim2.fromOffset(12, headerHeight)
    scroll.Size = UDim2.new(1, -24, 0, cardHeight)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 3
    scroll.VerticalScrollBarInset = Enum.ScrollBarInset.Always
    scroll.ScrollingDirection = Enum.ScrollingDirection.Y
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.CanvasSize = UDim2.new()
    scroll.Parent = panel
    local grid = Instance.new("UIGridLayout")
    grid.SortOrder = Enum.SortOrder.LayoutOrder
    grid.FillDirectionMaxCells = 2
    grid.CellPadding = UDim2.fromOffset(gap, gap)
    grid.CellSize = UDim2.new(0.5, -gap / 2 - 2, 0, cardHeight)
    grid.Parent = scroll
    local empty = label(panel, "Choose Tracked Materials in Farm → Performance", UDim2.fromOffset(12, headerHeight), UDim2.new(1, -24, 0, 24))
    empty.TextColor3 = muted
    empty.Visible = false
    local drag, dragInput, startInput, startPosition
    local floatingPosition = panel.Position
    local function clampPosition(x, y)
        local camera = workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        return math.clamp(x, 0, math.max(0, viewport.X - panel.AbsoluteSize.X)), math.clamp(y, 0, math.max(0, viewport.Y - panel.AbsoluteSize.Y - 40))
    end
    function self:setPosition(value)
        if type(value) ~= "table" or type(value.x) ~= "number" or type(value.y) ~= "number" or value.x ~= value.x or value.y ~= value.y then return end
        local x, y = clampPosition(value.x, value.y)
        floatingPosition = UDim2.fromOffset(x, y)
        if not backdrop.Visible then panel.Position = floatingPosition end
    end
    function self:position() return { x = floatingPosition.X.Offset, y = floatingPosition.Y.Offset } end
    function self:onShowGame(callback)
        table.insert(connections, showGame.Activated:Connect(callback))
    end
    function self:setGameView(black, needsRestore)
        if backdrop.Visible ~= black then
            backdrop.Visible = black
            drag = false
            panel.AnchorPoint = black and Vector2.new(0.5, 0.5) or Vector2.zero
            panel.Position = black and UDim2.fromScale(0.5, 0.55) or floatingPosition
            local viewport = gui.AbsoluteSize
            scale.Scale = black and math.clamp((viewport.X - 24) / panelWidth, 0.5, 1) or 1
            gui.IgnoreGuiInset = black
        end
        showGame.Visible = black or needsRestore
        gui.DisplayOrder = showGame.Visible and 1100 or 80
        panel.Visible = black or settings.values.showTracker
        gui.Enabled = panel.Visible or showGame.Visible
    end
    table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if backdrop.Visible then scale.Scale = math.clamp((gui.AbsoluteSize.X - 24) / panelWidth, 0.5, 1) end
    end))
    table.insert(connections, title.InputBegan:Connect(function(input)
        if backdrop.Visible then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            drag, dragInput, startInput, startPosition = true, input, input.Position, panel.Position
        end
    end))
    table.insert(connections, Input.InputChanged:Connect(function(input)
        if not drag then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput then
            local delta = input.Position - startInput
            self:setPosition({ x = startPosition.X.Offset + delta.X, y = startPosition.Y.Offset + delta.Y })
        end
    end))
    table.insert(connections, Input.InputEnded:Connect(function(input)
        if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 then drag = false end
    end))
    table.insert(connections, Input.WindowFocusReleased:Connect(function() drag = false end))
    function self:snapshot(now)
        if not self.model then return { elapsedSeconds = 0, resources = {} } end
        local result = self.model:snapshot(settings.values.statsResources, now)
        for _, resource in ipairs(result.resources) do resource.name = Items.get(resource.id).displayName end
        return result
    end
    function self:reset()
        if self.model then self.model:reset(os.clock()) end
        self.lastReport = os.clock()
    end
    function self:send(manual)
        self.reportSequence += 1
        webhook:enqueue("stats", self:snapshot(os.clock()), "stats/" .. self.reportSequence, manual)
    end
    function self:tick(now)
        panel.Visible = backdrop.Visible or settings.values.showTracker
        gui.Enabled = panel.Visible or showGame.Visible
        if now < self.nextSample then return end
        self.nextSample = now + 1
        local balances = Fusion.peek(Data.Items)
        if not balances then return end
        if not self.model then self.model = Model.new(balances, now) else self.model:sample(balances) end
        if panel.Visible then
            local snapshot = self:snapshot(now)
            local selected = {}
            for index, resource in ipairs(snapshot.resources) do
                selected[resource.id] = true
                local row = rows[resource.id]
                if not row then
                    local frame = Instance.new("Frame")
                    frame.BackgroundColor3 = Color3.fromRGB(31, 34, 40)
                    frame.BorderSizePixel = 0
                    frame.Parent = scroll
                    local rounding = Instance.new("UICorner")
                    rounding.CornerRadius = UDim.new(0, 6)
                    rounding.Parent = frame
                    local icon = Instance.new("ImageLabel")
                    icon.BackgroundTransparency = 1
                    icon.Position = UDim2.fromOffset(9, 8)
                    icon.Size = UDim2.fromOffset(24, 24)
                    icon.ScaleType = Enum.ScaleType.Fit
                    local itemIcon = Items.get(resource.id).icon
                    if type(itemIcon) == "string" then icon.Image = itemIcon end
                    icon.Parent = frame
                    row = {
                        frame = frame,
                        balance = label(frame, "", UDim2.fromOffset(10, 34), UDim2.new(1, -20, 0, 26)),
                        earned = label(frame, "", UDim2.fromOffset(10, 62), UDim2.new(1, -20, 0, 15)),
                        rate = label(frame, "", UDim2.fromOffset(10, 77), UDim2.new(1, -20, 0, 15)),
                    }
                    label(frame, resource.name, UDim2.fromOffset(39, 8), UDim2.new(1, -47, 0, 24))
                    row.balance.TextSize = 22
                    row.balance.Font = Enum.Font.GothamBold
                    row.earned.TextColor3 = accent
                    row.rate.TextColor3 = muted
                    row.rate.TextSize = 11
                    rows[resource.id] = row
                end
                row.frame.LayoutOrder = index
                row.balance.Text = compact(resource.balance)
                row.earned.Text = "+" .. compact(resource.earned) .. " this session"
                row.rate.Text = "~" .. compact(resource.perHour) .. " earned/hr"
            end
            for id, row in pairs(rows) do if not selected[id] then row.frame:Destroy(); rows[id] = nil end end
            local count = #snapshot.resources
            empty.Visible = count == 0
            scroll.Visible = count > 0
            grid.CellSize = count == 1 and UDim2.new(1, -4, 0, cardHeight) or UDim2.new(0.5, -gap / 2 - 2, 0, cardHeight)
            local visibleRows = math.min(math.ceil(count / 2), 2)
            local height = count == 0 and 24 or visibleRows * (cardHeight + gap) - gap
            scroll.Size = UDim2.new(1, -24, 0, height)
            panel.Size = UDim2.fromOffset(panelWidth, headerHeight + height + 12)
            local elapsed = math.floor(snapshot.elapsedSeconds)
            timer.Text = string.format("%02d:%02d:%02d", elapsed // 3600, elapsed // 60 % 60, elapsed % 60)
            if not backdrop.Visible then self:setPosition(self:position()) end
        end
        if settings.values.statsWebhook and settings.values.webhook then
            if now - self.lastReport >= settings.values.statsInterval then self:send(false); self.lastReport = now end
        else self.lastReport = now end
    end
    function self:destroy()
        for _, connection in ipairs(connections) do connection:Disconnect() end
        gui:Destroy()
    end
    return self
end

return Stats
