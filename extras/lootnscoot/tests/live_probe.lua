-- In-game, read-only native data validation:
-- /lua run lootnscoot/tests/live_probe
-- Optional full-item lookup test (first inspect a listed item in EQ):
-- /lua run lootnscoot/tests/live_probe details
local mq = require('mq')
local args = { ... }
local filename = mq.configDir .. '/../Logs/advloot_live_' .. mq.TLO.Me.CleanName()
    .. '_' .. os.date('%Y%m%d_%H%M%S') .. '.tsv'
local output = assert(io.open(filename, 'w'))
local function log(...)
    local fields = { ... }
    for i, value in ipairs(fields) do fields[i] = tostring(value):gsub('[\t\r\n]', ' ') end
    output:write(table.concat(fields, '\t'), '\n')
    output:flush()
end
local first
local function checkList(prefix)
    local count = mq.TLO.AdvLoot[prefix .. 'RowCount']()
    assert(type(count) == 'number' and count >= 0, prefix .. 'RowCount unavailable; reload MQ2Main')
    log('COUNT', prefix, count, mq.TLO.AdvLoot[prefix .. 'Count']())
    for index = 1, count do
        local item = mq.TLO.AdvLoot[prefix .. 'List'](index)
        local id, lootID = item.ID(), item.LootID()
        assert(type(id) == 'number' and id > 0, 'Invalid row item ID')
        assert(type(lootID) == 'number', 'Invalid native loot ID')
        assert(type(item.Stackable()) == 'boolean', 'Invalid Stackable')
        assert(type(item.MaxStack()) == 'number', 'Invalid MaxStack')
        assert(type(item.NoDrop()) == 'boolean', 'Invalid NoDrop')
        assert(type(item.ActivelyManaged()) == 'boolean', 'Invalid ActivelyManaged')
        assert(type(item.CorpseID()) == 'number', 'Invalid raw corpse ID')
        assert(type(item.TotalQuantity()) == 'number', 'Invalid total quantity')
        if item.DetailCount() > 0 then
            assert(item.TotalQuantity() >= item.StackSize(), 'Total quantity below first detail quantity')
            assert(type(item.CorpseName()) == 'string', 'Missing raw corpse name')
        end
        if item.Stackable() then assert(item.MaxStack() > 0, 'Invalid maximum stack size') end
        log('ROW', prefix, index, id, item.Name(), lootID, item.Stackable(), item.MaxStack(),
            item.StackSize(), item.TotalQuantity(), item.CorpseID(), item.CorpseName() or 'NULL',
            item.NoDrop(), item.ActivelyManaged(), item.Need(), item.Greed(), item.No(),
            item.AlwaysNeed(), item.AlwaysGreed(), item.Never())
        first = first or { prefix = prefix, index = index, id = id, lootID = lootID }
    end
    assert(mq.TLO.AdvLoot[prefix .. 'List'](count + 1).ID() == nil, 'Out-of-range row accepted')
end
local ok, err = pcall(function()
    assert(mq.TLO.MacroQuest.GameState() == 'INGAME', 'Enter the game first')
    log('CHAR', mq.TLO.Me.CleanName(), mq.TLO.Me.Class.ShortName(), mq.TLO.Zone.ShortName())
    log('MODE', mq.TLO.Me.UseAdvancedLooting(), mq.TLO.Window('AdvancedLootWnd').Open())
    checkList('P')
    checkList('S')
    if args[1] == 'details' then
        assert(first, 'No loot row available for inspection')
        assert(mq.TLO.Plugin('MQ2ItemDisplay').IsLoaded(), 'Load MQ2ItemDisplay first')
        assert(not mq.TLO.Window('ConfirmationDialogBox').Open(), 'Resolve confirmation first')
        assert(mq.TLO.AdvLoot.LootInProgress() == false, 'Wait for loot in progress')
        local row = mq.TLO.AdvLoot[first.prefix .. 'List'](first.index)
        assert(row.ID() == first.id and row.LootID() == first.lootID, 'Row changed before inspection')
        local full = mq.TLO.DisplayItem('id ' .. first.id).Item
        assert(full.ID() == first.id, 'Inspect the first listed item in EQ (hold right-click), then rerun with details')
        package.path = mq.luaDir .. '/lootnscoot/?.lua;' .. package.path
        local resolved = require('lib.advanced_loot').realItem({ id = first.id })
        assert(resolved and resolved.ID() == first.id, 'LootNScoot full-item lookup failed')
        log('DETAILS', full.ID(), full.Name(), full.StackSize(), full.Value(), full.Lore())
    end
end)
log(ok and 'PASS' or 'FAIL', err or 'Native loot data checks completed')
output:close()
print('Advanced Loot live probe: ' .. (ok and 'PASS' or tostring(err)) .. ' (' .. filename .. ')')
if not ok then error(err) end
