local Model = {}

function Model.new(balances, now)
    local self = { baseline = table.clone(balances), current = table.clone(balances), earned = {}, startedAt = now }

    function self:sample(values)
        for id in pairs(self.current) do
            if values[id]==nil then self.current[id]=nil end
        end
        for id, balance in pairs(values) do
            local increase = balance - (self.current[id] or 0)
            if increase > 0 then self.earned[id] = (self.earned[id] or 0) + increase end
            self.current[id]=balance
        end
    end

    function self:reset(now)
        self.baseline = table.clone(self.current)
        table.clear(self.earned)
        self.startedAt = now
    end

    function self:snapshot(ids, now, buffer)
        local elapsed = math.max(0, now - self.startedAt)
        -- Only display callers supply a buffer. Reports keep independent snapshots.
        local result = buffer or {resources={}}
        local rows = result.resources
        for index, id in ipairs(ids) do
            local balance = self.current[id] or 0
            local net = balance - (self.baseline[id] or 0)
            local earned = self.earned[id] or 0
            local row=rows[index] or {}
            row.id,row.balance,row.net,row.earned=id,balance,net,earned
            row.perHour=elapsed>0 and earned*3600/elapsed or 0
            rows[index]=row
        end
        for index=#rows,#ids+1,-1 do rows[index]=nil end
        result.elapsedSeconds=elapsed
        return result
    end

    return self
end

return Model
