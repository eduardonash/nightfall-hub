return function(id, banner, getWorld)
    if not banner then return nil end
    local name = banner.displayName or tostring(id)
    if banner.world == nil then return name end
    local world = getWorld(banner.world)
    return name .. " · " .. (world and world.displayName or tostring(banner.world))
end
