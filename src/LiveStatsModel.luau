local Model = {}

function Model.new(balances, now)
    local self = { baseline = table.clone(balances), current = table.clone(balances), startedAt = now }

    function self:sample(values)
        self.current = table.clone(values)
    end

    function self:reset(now)
        self.baseline = table.clone(self.current)
        self.startedAt = now
    end

    function self:snapshot(ids, now)
        local elapsed = math.max(0, now - self.startedAt)
        local rows = {}
        for _, id in ipairs(ids) do
            local balance = self.current[id] or 0
            local net = balance - (self.baseline[id] or 0)
            table.insert(rows, { id = id, balance = balance, net = net, perHour = elapsed > 0 and net * 3600 / elapsed or 0 })
        end
        return { elapsedSeconds = elapsed, resources = rows }
    end

    return self
end

return Model
