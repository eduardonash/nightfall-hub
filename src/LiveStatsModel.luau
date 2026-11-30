local Model = {}

function Model.new(balances, now)
    local self = { baseline = table.clone(balances), current = table.clone(balances), earned = {}, startedAt = now }

    function self:sample(values)
        for id, balance in pairs(values) do
            local increase = balance - (self.current[id] or 0)
            if increase > 0 then self.earned[id] = (self.earned[id] or 0) + increase end
        end
        self.current = table.clone(values)
    end

    function self:reset(now)
        self.baseline = table.clone(self.current)
        table.clear(self.earned)
        self.startedAt = now
    end

    function self:snapshot(ids, now)
        local elapsed = math.max(0, now - self.startedAt)
        local rows = {}
        for _, id in ipairs(ids) do
            local balance = self.current[id] or 0
            local net = balance - (self.baseline[id] or 0)
            local earned = self.earned[id] or 0
            table.insert(rows, { id = id, balance = balance, net = net, earned = earned, perHour = elapsed > 0 and earned * 3600 / elapsed or 0 })
        end
        return { elapsedSeconds = elapsed, resources = rows }
    end

    return self
end

return Model
