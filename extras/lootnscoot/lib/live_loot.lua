-- Keep the traditional corpse path separate from Live's Advanced Loot UI.
local mq = require('mq')
local M = {}

function M.mode()
    local preference = mq.TLO.Me.UseAdvancedLooting()
    if preference == true or mq.TLO.Window('AdvancedLootWnd').Open() == true then
        return 'advanced'
    end
    if preference == false then return 'corpse' end
    return 'unknown'
end

function M.canLoot()
    return M.mode() == 'corpse'
end

return M
