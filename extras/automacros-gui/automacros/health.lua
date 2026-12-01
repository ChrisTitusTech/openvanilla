-- Local character health. Percent HP is rounded down by MacroQuest.
local Me = require('automacros.tlo').TLO.Me
local M = {}

function M.dead()
    local state = Me.State()
    return Me.Hovering() == true or state == 'DEAD' or state == 'HOVER'
end

-- Return nil for unavailable data. Represent a confirmed living fraction
-- below one percent as one so existing survival thresholds still apply.
function M.percent()
    if M.dead() then return nil end
    local percent = tonumber(Me.PctHPs())
    if not percent or percent < 0 or percent > 100 then return nil end
    if percent == 0 then
        local current = tonumber(Me.CurrentHPs())
        if not current or current <= 0 then return nil end
        return 1
    end
    return percent
end

return M
