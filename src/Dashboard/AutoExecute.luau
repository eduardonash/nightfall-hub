local AutoExecute = {}

-- This snapshot travels with a single queued launch. No file or profile writes.
function AutoExecute.snapshot(values,config,spent)
    local copy=table.clone(values)
    copy.webhookAddress=nil
    return {config=config,values=copy,summonSpent=spent or 0}
end

function AutoExecute.new(universe, queue, loader)
    local self = { available = type(queue) == "function", queued = false }
    self.enabled = self.available
    -- Wait for departure so unloading the Hub can cancel automatic travel.
    function self:depart(resume)
        if not self.available or not self.enabled or self.queued then return end
        self.queued = true
        local source = string.format([[
if not game:IsLoaded() then game.Loaded:Wait() end
if game.GameId ~= %d then return end
local env = getgenv()
if env.NightfallResumeToken or (env.NightfallRunner and not env.NightfallRunner.stopped) then return end
if env.AnimeChampionsDashboard and not env.AnimeChampionsDashboard.destroyed then return end
if env.NightfallHubStarting then return end
env.NightfallHubStarting = true
local ok, err = pcall(function()
%s
end)
env.NightfallHubStarting = nil
if not ok then warn("Nightfall Hub failed to reopen: " .. tostring(err)) end
]], universe, loader .. "\n" .. (resume or ""))
        local ok, result = pcall(queue, source)
        if not ok or result == false then
            self.queued = false
            return "Could not queue Nightfall Hub for this teleport."
        end
    end
    return self
end

return AutoExecute
