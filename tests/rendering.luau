local Rendering = require("../src/Rendering")
local calls = {}
local fail = true
local rendering = Rendering.new(function(enabled)
    table.insert(calls, enabled)
    if fail then error("Temporarily unavailable") end
end)

rendering:update(false, 0)
assert(#calls == 0)
rendering:update(true, 0)
assert(#calls == 1 and calls[1] == false and rendering.uncertain)
rendering:update(true, 0.1)
assert(#calls == 1, "Wait before retrying the same request")
fail = false
rendering:update(true, 0.5)
assert(#calls == 2 and rendering.disabled and not rendering.uncertain)
fail = true
rendering:update(false, 0.6)
assert(#calls == 3 and calls[3] and rendering.disabled and rendering.uncertain)
fail = false
rendering:update(false, 0.7, true)
assert(#calls == 4 and calls[4] and not rendering.disabled and not rendering.uncertain)

fail = true
rendering:update(true, 1)
rendering:update(true, 1.5)
rendering:update(true, 2)
rendering:update(true, 3)
assert(#calls == 7 and rendering.attempts == 3, "Limit retries on an unsupported client")
fail = false
rendering:update(false, 3.1)
assert(#calls == 8 and calls[8] and not rendering.uncertain, "Restore after a disable attempt that may have partially applied")
print("Rendering tests passed for retry, cancellation and immediate recovery")
