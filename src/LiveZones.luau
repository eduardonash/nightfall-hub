local Zones = {}
local radius = 25

function Zones.select(zones, cursor, enemies)
    local count = #zones
    for offset = 0, count - 1 do
        local index = (cursor - 1 + offset) % count + 1
        local center = zones[index]
        local candidates = {}
        for _, enemy in ipairs(enemies) do
            local dx = enemy.position.X - center.X
            local dz = enemy.position.Z - center.Z
            if dx * dx + dz * dz <= radius * radius then
                table.insert(candidates, enemy)
            end
        end
        if #candidates > 0 then return index, candidates end
    end
    return nil, {}
end

function Zones.new()
    local folders = {}
    local visible, activeMarker
    local inactiveColor = Color3.fromRGB(91, 155, 242)
    local activeColor = Color3.fromRGB(75, 222, 121)
    local self = {worlds = {}}

    function self:highlight(marker)
        if marker == activeMarker then return end
        if activeMarker then activeMarker.Color = inactiveColor end
        activeMarker = marker
        if marker then marker.Color = activeColor end
    end

    function self:show(worldId)
        local folder = folders[worldId]
        if visible == folder then return end
        self:highlight(nil)
        if visible then visible.Parent = nil end
        visible = folder
        if folder then folder.Parent = workspace end
    end

    local function addCenter(worldId,center)
        local queue = self.worlds[worldId]
        if not queue then
            local folder = Instance.new("Folder")
            folder.Name = "NightfallFarmZones"
            folders[worldId] = folder
            queue = {centers = {}, markers = {}, cursor = 1}
            self.worlds[worldId] = queue
        end
        local number = #queue.centers + 1
        local marker = Instance.new("Part")
        marker.Name = "Zone " .. number
        marker.Shape = Enum.PartType.Cylinder
        marker.Size = Vector3.new(0.14, radius * 2, radius * 2)
        marker.CFrame = CFrame.new(center + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2)
        marker.Anchored = true
        marker.CanCollide = false
        marker.CanTouch = false
        marker.CanQuery = false
        marker.CastShadow = false
        marker.Material = Enum.Material.Neon
        marker.Color = inactiveColor
        marker.Transparency = 0.72

        local badge = Instance.new("BillboardGui")
        badge.Size = UDim2.fromOffset(92, 27)
        badge.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
        badge.MaxDistance = 180
        badge.AlwaysOnTop = true
        local label = Instance.new("TextLabel")
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundTransparency = 1
        label.Text = "ZONE " .. number
        label.TextColor3 = Color3.new(1, 1, 1)
        label.TextStrokeTransparency = 0.2
        label.TextSize = 16
        label.Font = Enum.Font.GothamBold
        label.Parent = badge
        badge.Parent = marker
        marker.Parent = folders[worldId]
        queue.centers[number] = center
        queue.markers[number] = marker
        return number
    end

    function self:add(worldId,character,root)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character, folders[worldId]}
        params.RespectCanCollide = true
        local floor = workspace:Raycast(root.Position, Vector3.new(0, -30, 0), params)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local height = root.Size.Y / 2 + (humanoid and humanoid.HipHeight or 2)
        local center = Vector3.new(root.Position.X, floor and floor.Position.Y or root.Position.Y - height, root.Position.Z)
        local number=addCenter(worldId,center)
        self:show(worldId)
        return number
    end

    function self:snapshot()
        local saved={}
        for id,q in pairs(self.worlds) do
            local centers={}
            for i,c in ipairs(q.centers) do centers[i]={c.X,c.Y,c.Z} end
            saved[id]={centers=centers,cursor=q.cursor}
        end
        return saved
    end

    function self:restore(saved)
        self:clear()
        for id,q in pairs(saved) do
            for _,xyz in ipairs(q.centers) do addCenter(id,Vector3.new(table.unpack(xyz))) end
            if self.worlds[id] then self.worlds[id].cursor=q.cursor end
        end
    end

    function self:reset()
        self:highlight(nil)
        for _, queue in pairs(self.worlds) do queue.cursor = 1 end
    end

    function self:clear()
        self:highlight(nil)
        for _, folder in pairs(folders) do folder:Destroy() end
        table.clear(folders)
        table.clear(self.worlds)
        visible = nil
    end

    return self
end

return Zones
