local Rendering = {}

function Rendering.new(setEnabled)
    local self = {disabled = false, requested = false, uncertain = false, attempts = 0, retryAt = 0}

    function self:update(disabled, now, force)
        if disabled ~= self.requested or force then
            self.requested, self.attempts, self.retryAt = disabled, 0, 0
        end
        if self.disabled == disabled and not self.uncertain then return end
        if self.attempts >= 3 or now < self.retryAt then return end

        local ok, result = pcall(setEnabled, not disabled)
        if ok and result ~= false then
            self.disabled, self.uncertain, self.attempts = disabled, false, 0
        else
            self.uncertain = true
            self.attempts += 1
            self.retryAt = now + 0.5
        end
    end

    return self
end

return Rendering
