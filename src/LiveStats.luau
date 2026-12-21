local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Fusion = require(game.ReplicatedStorage.Packages.Fusion)
local Data = require(game.ReplicatedStorage.Client.services.ClientDataService).Fusion
local Items = require(game.ReplicatedStorage.Shared.ItemDefs)
local Stats = {}
local cellWidth, height = 125, 36
local muted = Color3.fromRGB(171, 181, 200)
local rates = {gems=Color3.fromRGB(117,223,255),gold=Color3.fromRGB(255,205,106)}
local function fit(text, maximum)
    text.TextScaled=true
    local limit=Instance.new("UITextSizeConstraint")
    limit.MaxTextSize=maximum
    limit.MinTextSize=8
    limit.Parent=text
end

local function compact(value)
    local magnitude = math.abs(value)
    if magnitude >= 1e12 then return string.format("%.1ft", value / 1e12) end
    if magnitude >= 1e9 then return string.format("%.1fb", value / 1e9) end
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
    local panel = Instance.new("Frame")
    panel.Name = "Tracker"
    panel.Position = UDim2.fromOffset(18, 90)
    panel.Size = UDim2.fromOffset(316, height)
    panel.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
    panel.BorderSizePixel = 0
    panel.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, height/2)
    corner.Parent = panel
    local border = Instance.new("UIStroke")
    border.Color = Color3.fromRGB(76, 81, 91)
    border.Thickness = 1
    border.Parent = panel
    local timer = label(panel, "00:00", UDim2.new(1,-58,0,0), UDim2.fromOffset(46,height), Enum.TextXAlignment.Right)
    timer.TextColor3 = muted
    timer.Font = Enum.Font.GothamBold
    timer.Active = true
    fit(timer,12)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Position = UDim2.fromOffset(8,0)
    scroll.Size = UDim2.fromOffset(2*cellWidth,height)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = muted
    scroll.ScrollingDirection = Enum.ScrollingDirection.X
    scroll.CanvasSize = UDim2.new()
    scroll.Parent = panel
    local empty = label(panel, "Choose Tracked Materials", UDim2.fromOffset(14,0), UDim2.new(1,-94,0,height))
    empty.TextColor3 = muted
    empty.Visible = false
    local drag, dragInput, startInput, startPosition
    local function clampPosition(x, y)
        local camera = workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        return math.clamp(x, 0, math.max(0, viewport.X - panel.AbsoluteSize.X)), math.clamp(y, 0, math.max(0, viewport.Y - panel.AbsoluteSize.Y - 40))
    end
    function self:setPosition(value)
        if type(value) ~= "table" or type(value.x) ~= "number" or type(value.y) ~= "number" or value.x ~= value.x or value.y ~= value.y then return end
        local x, y = clampPosition(value.x, value.y)
        panel.Position = UDim2.fromOffset(x, y)
    end
    function self:position() return { x = panel.Position.X.Offset, y = panel.Position.Y.Offset } end
    table.insert(connections, timer.InputBegan:Connect(function(input)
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
    local display={elapsedSeconds=0,resources={}}
    local selected={}
    function self:snapshot(now, forDisplay)
        if not self.model then return { elapsedSeconds = 0, resources = {} } end
        local result = self.model:snapshot(settings.values.statsResources, now, forDisplay and display or nil)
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
        local visible=settings.values.showTracker and not settings.values.blackScreen
        if gui.Enabled~=visible then gui.Enabled=visible end
        if now < self.nextSample then return end
        self.nextSample = now + 1
        local balances = Fusion.peek(Data.Items)
        if not balances then return end
        if not self.model then self.model = Model.new(balances, now) else self.model:sample(balances) end
        if gui.Enabled then
            local snapshot = self:snapshot(now,true)
            table.clear(selected)
            for index, resource in ipairs(snapshot.resources) do
                selected[resource.id] = true
                local row = rows[resource.id]
                if not row then
                    local frame = Instance.new("Frame")
                    frame.Name = resource.id
                    frame.BackgroundTransparency = 1
                    frame.Size = UDim2.fromOffset(cellWidth,height)
                    frame.Parent = scroll
                    local divider=Instance.new("Frame")
                    divider.Size=UDim2.fromOffset(1,16)
                    divider.Position=UDim2.fromOffset(0,10)
                    divider.BorderSizePixel=0
                    divider.BackgroundColor3=border.Color
                    divider.Parent=frame
                    local icon = Instance.new("ImageLabel")
                    icon.BackgroundTransparency = 1
                    icon.Position = UDim2.fromOffset(6,9)
                    icon.Size = UDim2.fromOffset(18,18)
                    icon.ScaleType = Enum.ScaleType.Fit
                    local itemIcon = Items.get(resource.id).icon
                    if type(itemIcon)=="string" and itemIcon~="" then
                        icon.Image=itemIcon
                    else
                        label(frame,resource.name:sub(1,2),icon.Position,icon.Size,Enum.TextXAlignment.Center)
                    end
                    icon.Parent=frame
                    row = {
                        frame=frame, divider=divider,
                        earned=label(frame,"",UDim2.fromOffset(27,0),UDim2.fromOffset(45,height)),
                        rate=label(frame,"",UDim2.fromOffset(74,0),UDim2.fromOffset(47,height),Enum.TextXAlignment.Right),
                    }
                    row.earned.Font=Enum.Font.GothamBold
                    row.rate.TextColor3=rates[resource.id] or muted
                    fit(row.earned,13)
                    fit(row.rate,12)
                    rows[resource.id] = row
                end
                if row.index~=index then
                    row.index=index
                    row.frame.Position=UDim2.fromOffset((index-1)*cellWidth,0)
                    row.divider.Visible=index>1
                end
                row.earned.Text = "+" .. compact(resource.earned)
                row.rate.Text = compact(resource.perHour) .. "/h"
            end
            for id, row in pairs(rows) do if not selected[id] then row.frame:Destroy(); rows[id] = nil end end
            local count = #snapshot.resources
            local viewport=workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
            local elapsed=math.floor(snapshot.elapsedSeconds)
            local clockWidth=elapsed>=3600 and 78 or 58
            if count~=self.layoutCount or viewport~=self.viewport or clockWidth~=self.clockWidth then
                self.viewport,self.layoutCount,self.clockWidth=viewport,count,clockWidth
                empty.Visible=count==0
                scroll.Visible=count>0
                local desired=count==1 and cellWidth or 2*cellWidth
                local width=math.min(desired+8+clockWidth,viewport and viewport.X or 336)
                local visibleWidth=math.max(1,width-8-clockWidth)
                panel.Size=UDim2.fromOffset(width,height)
                timer.Position=UDim2.new(1,-clockWidth,0,0)
                timer.Size=UDim2.fromOffset(clockWidth-12,height)
                scroll.Size=UDim2.fromOffset(visibleWidth,height)
                scroll.CanvasSize=UDim2.fromOffset(count*cellWidth,0)
                scroll.ScrollingEnabled=count*cellWidth>visibleWidth
                scroll.CanvasPosition=Vector2.zero
                self:setPosition(self:position())
            end
            timer.Text=elapsed>=3600 and string.format("%02d:%02d:%02d",elapsed//3600,elapsed//60%60,elapsed%60)
                or string.format("%02d:%02d",elapsed//60,elapsed%60)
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
