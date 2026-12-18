local Overlay = {}

local colors = {
    white = Color3.fromRGB(235, 240, 249), muted = Color3.fromRGB(159, 172, 191),
    orange = Color3.fromRGB(255, 180, 102), cyan = Color3.fromRGB(118, 217, 242),
    green = Color3.fromRGB(125, 225, 182), purple = Color3.fromRGB(193, 170, 245),
    gold = Color3.fromRGB(250, 212, 116),
}

local function amount(value)
    return string.format("%.0f", value):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

function Overlay.new(player, toggle, resolveReward)
    local destroyed=false
    local function set(object,property,value)
        if object[property]~=value then object[property]=value end
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "NightfallFarmOverlay"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 90
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local function frame(parent, name, x, y, width, height)
        local object = Instance.new("Frame")
        object.Name = name
        object.Position = UDim2.fromOffset(x, y)
        object.Size = UDim2.fromOffset(width, height)
        object.BackgroundTransparency = 1
        object.BorderSizePixel = 0
        object.Parent = parent
        return object
    end
    local function label(parent, name, text, x, y, width, height, size, color)
        local object = Instance.new("TextLabel")
        object.Name = name
        object.Position = UDim2.fromOffset(x, y)
        object.Size = UDim2.fromOffset(width, height)
        object.BackgroundTransparency = 1
        object.Font = Enum.Font.GothamMedium
        object.TextSize = size
        object.TextColor3 = color or colors.white
        object.TextXAlignment = Enum.TextXAlignment.Center
        object.TextWrapped = true
        object.Text = text
        object.Parent = parent
        return object
    end

    local background = frame(gui, "BlackScreen", 0, 0, 0, 0)
    background.Size = UDim2.fromScale(1, 1)
    background.BackgroundTransparency = 0
    background.BackgroundColor3 = Color3.new(0, 0, 0)
    local body = frame(background, "Summary", 0, 0, 680, 520)
    body.AnchorPoint = Vector2.new(0.5, 0.5)
    body.Position = UDim2.fromScale(0.5, 0.5)
    local scale = Instance.new("UIScale")
    scale.Parent = body
    local function resize()
        local camera = workspace.CurrentCamera
        if camera then
            local viewport = camera.ViewportSize
            scale.Scale = math.max(0.1, math.min(1.1, (viewport.X - 32) / 680, (viewport.Y - 130) / 520))
        end
    end
    resize()
    local camera = workspace.CurrentCamera
    local resizeConnection = camera and camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)

    label(body, "Title", "Nightfall · Auto Farm", 0, 0, 680, 38, 28, colors.orange)
    local status = label(body, "Status", "Initializing", 0, 80, 680, 48, 24, colors.green)
    local progress = label(body, "Progress", "", 0, 148, 680, 28, 20, colors.purple)
    label(body, "RewardHeading", "Session gains · approximate gains/hour", 0, 214, 680, 26, 18, colors.muted)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "RewardRows"
    scroll.Position = UDim2.fromOffset(160, 251)
    scroll.Size = UDim2.fromOffset(360, 178)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = colors.muted
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.CanvasSize = UDim2.new()
    scroll.Parent = body
    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 6)
    list.Parent = scroll
    local rewardRows, selected = {}, {}
    local rewardColors = { gold=colors.gold, gems=colors.cyan, raid_medal=colors.purple }
    local function addReward(key, order)
        local color = rewardColors[key] or colors.green
        local row = frame(scroll, key:gsub("/", "_"), 0, 0, 352, 40)
        row.LayoutOrder = order
        local name, icon = resolveReward(key)
        if type(icon) == "string" and icon ~= "" then
            local picture = Instance.new("ImageLabel")
            picture.Name = "Icon"
            picture.Position = UDim2.fromOffset(4, 5)
            picture.Size = UDim2.fromOffset(30, 30)
            picture.BackgroundTransparency = 1
            picture.Image = icon
            picture.ScaleType = Enum.ScaleType.Fit
            picture.Parent = row
        else
            label(row, "Icon", "◆", 4, 5, 30, 30, 22, color)
        end
        local caption = label(row, "Name", name, 48, 0, 164, 40, 22, color)
        caption.TextXAlignment = Enum.TextXAlignment.Left
        caption.TextWrapped = false
        caption.TextTruncate = Enum.TextTruncate.AtEnd
        local value = label(row, "Value", "0", 216, 0, 132, 23, 23, colors.white)
        value.TextXAlignment = Enum.TextXAlignment.Right
        value.TextWrapped = false
        value.TextScaled = true
        local constraint = Instance.new("UITextSizeConstraint")
        constraint.MinTextSize = 16
        constraint.MaxTextSize = 23
        constraint.Parent = value
        local rate = label(row, "PerHour", "~ 0/h", 202, 23, 146, 17, 15, colors.muted)
        rate.TextXAlignment = Enum.TextXAlignment.Right
        rate.TextWrapped = false
        rate.TextScaled = true
        local rateConstraint = Instance.new("UITextSizeConstraint")
        rateConstraint.MinTextSize = 11
        rateConstraint.MaxTextSize = 15
        rateConstraint.Parent = rate
        rewardRows[key] = { value=value, rate=rate, row=row }
    end

    local timeRow = frame(body, "SessionTime", 218, 464, 244, 30)
    local clock = frame(timeRow, "ClockIcon", 2, 7, 16, 16)
    local circle = Instance.new("UICorner")
    circle.CornerRadius = UDim.new(1, 0)
    circle.Parent = clock
    local outline = Instance.new("UIStroke")
    outline.Color = colors.muted
    outline.Parent = clock
    local function hand(name, x, y, width, height)
        local object = frame(clock, name, x, y, width, height)
        object.BackgroundTransparency = 0
        object.BackgroundColor3 = colors.muted
    end
    hand("MinuteHand", 7, 3, 2, 6)
    hand("HourHand", 7, 8, 5, 2)
    local runtime = label(timeRow, "Runtime", "Session 00:00:00", 28, 0, 216, 30, 20, colors.muted)
    runtime.TextXAlignment = Enum.TextXAlignment.Left

    local controls = Instance.new("ScreenGui")
    controls.Name = "NightfallFarmOverlayControls"
    controls.ResetOnSpawn = false
    controls.IgnoreGuiInset = true
    controls.DisplayOrder = 1100
    controls.Enabled = false
    local button = Instance.new("TextButton")
    button.Name = "ToggleGameView"
    button.AnchorPoint = Vector2.new(1, 0)
    button.Position = UDim2.new(1, -20, 0, 54)
    button.Size = UDim2.fromOffset(240, 40)
    button.BackgroundColor3 = Color3.fromRGB(28, 31, 38)
    button.TextColor3 = colors.white
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 15
    button.Text = "Show Game"
    button.Parent = controls
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = button
    local connection = button.Activated:Connect(toggle)
    local playerGui = player:WaitForChild("PlayerGui")
    gui.Enabled = false
    gui.Parent = playerGui
    controls.Parent = playerGui

    return {
        isVisible = function()
            return not destroyed and gui.Parent~=nil and gui.Enabled and background.Visible
        end,
        setView = function(_, blackScreen, needsRestore)
            set(gui, "Enabled", blackScreen)
            set(controls, "Enabled", blackScreen or needsRestore)
            set(button, "Text", needsRestore and "Show Game · Enable 3D" or "Show Game")
        end,
        update = function(self, activity, enemiesLeft, snapshot)
            if not self:isVisible() then return end
            set(status, "Text", "ϟ  " .. activity)
            set(progress, "Text", "Enemies left: " .. tostring(enemiesLeft or 0))
            local elapsed = math.floor(snapshot.elapsedSeconds)
            set(runtime, "Text", string.format("Session %02d:%02d:%02d", elapsed // 3600, elapsed // 60 % 60, elapsed % 60))
            table.clear(selected)
            for index, resource in ipairs(snapshot.resources) do
                local key = resource.id
                selected[key] = true
                if not rewardRows[key] then addReward(key, index) end
                local widgets = rewardRows[key]
                set(widgets.row, "LayoutOrder", index)
                set(widgets.value, "Text", amount(resource.earned))
                set(widgets.rate, "Text", "~ " .. amount(resource.perHour) .. "/h")
            end
            for key, widgets in pairs(rewardRows) do
                if not selected[key] then
                    widgets.row:Destroy()
                    rewardRows[key] = nil
                end
            end
        end,
        destroy = function()
            if destroyed then return end
            destroyed=true
            connection:Disconnect()
            if resizeConnection then resizeConnection:Disconnect() end
            controls:Destroy()
            gui:Destroy()
        end,
    }
end

return Overlay
