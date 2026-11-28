-- Live's Advanced Loot window does not expose the corpse item objects that LNS
-- uses for its rule engine. Do not toggle the player's preference or attempt
-- corpse looting while that mode is in effect.
local mq = require('mq')
local warned = false
local M = {}

function M.canLoot()
    if mq.TLO.Me.UseAdvancedLooting() ~= false or mq.TLO.Window('AdvancedLootWnd').Open() then
        if not warned then
            print('LootNScoot: disable Advanced Loot in EverQuest (and use traditional group looting) to enable corpse looting.')
            warned = true
        end
        return false
    end
    warned = false
    return true
end

return M
