-- Read-only diagnostic. Writes results in the active Lua directory.
local mq = require('mq')
local path = mq.luaDir .. '/migration-observed.txt'
local f = assert(io.open(path, 'w'))
local checks = {
 {'state', '${EverQuest.GameState}'},
 {'level', '${Me.Level}'},
 {'class', '${Me.Class.ID}'},
 {'hp', '${Me.CurrentHPs}'},
 {'hp_max', '${Me.MaxHPs}'},
 {'mana', '${Me.CurrentMana}'},
 {'endurance', '${Me.CurrentEndurance}'},
 {'zone', '${Zone.ID}'},
 {'spawn_id', '${Me.ID}'},
 {'spawn_count', '${SpawnCount}'},
 {'primary_id', '${Me.Inventory[primary].ID}'},
 {'primary_name', '${Me.Inventory[primary].Name}'},
 {'primary_type', '${Me.Inventory[primary].Type}'},
 {'free_inventory', '${Me.FreeInventory}'},
 {'buff1', '${Me.Buff[1].Spell.ID}'},
 {'ability', '${Me.CombatAbility[1].ID}'},
 {'bank_window', '${Window[BankWnd].Name}'},
 {'find_item_window', '${Window[FindItemWnd].Name}'},
 {'find_collection_button', '${Window[FindItemWnd].Child[FIW_SearchCollectionDepotButton].Name}'},
 {'zone_guide_window', '${Window[ZoneGuideWnd].Name}'},
 {'collection_window', '${Window[CollectionDepotWnd].Name}'},
 {'target_class', '${Target.Class.ID}'},
}
for _, check in ipairs(checks) do
 local ok, value = pcall(mq.parse, check[2])
 f:write(check[1], '=', tostring(value), ' ok=', tostring(ok), '\n')
 f:flush()
end
local function output(key, expr)
 local ok, value = pcall(mq.parse, expr)
 f:write(key, '=', tostring(value), ' ok=', tostring(ok), '\n'); f:flush()
 return value
end
local item_count = 0
for i = 0, 32 do
 local id = mq.parse('${Me.Inventory[' .. i .. '].ID}')
 if tonumber(id) and tonumber(id) > 0 then
  item_count = item_count + 1
  if item_count <= 3 then
   output('item_' .. i .. '_id', '${Me.Inventory[' .. i .. '].ID}')
   output('item_' .. i .. '_name', '${Me.Inventory[' .. i .. '].Name}')
   output('item_' .. i .. '_type', '${Me.Inventory[' .. i .. '].Type}')
  end
 end
end
f:write('occupied_inventory_slots=', item_count, '\n')
local buff_count = 0
local max_buff_slots = tonumber(mq.parse('${Me.MaxBuffSlots}')) or 0
for i = 1, max_buff_slots do
 local id = mq.parse('${Me.Buff[' .. i .. '].Spell.ID}')
 if tonumber(id) and tonumber(id) > 0 then
  buff_count = buff_count + 1
  if buff_count <= 3 then
   output('buff_' .. i .. '_spell_id', '${Me.Buff[' .. i .. '].Spell.ID}')
   output('buff_' .. i .. '_spell_name', '${Me.Buff[' .. i .. '].Spell.Name}')
  end
 end
end
f:write('resolved_long_buffs=', buff_count, '\n')
output('pack1_name', '${Me.Inventory[pack1].Name}')
output('pack1_slots', '${Me.Inventory[pack1].Container}')
output('pack1_contents', '${Me.Inventory[pack1].Items}')
output('buff_slots', '${Me.MaxBuffSlots}')
output('free_buff_slots', '${Me.FreeBuffSlots}')
output('ability_spell_name', '${Spell[5225].Name}')
output('big_bank_window', '${Window[BigBankWnd].Name}')
output('bank_collection_button', '${Window[BigBankWnd].Child[BNK_CollectionDepot].Name}')
f:close()
print('Migration data checks finished.')
