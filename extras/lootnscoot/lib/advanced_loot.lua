-- The native Advanced Loot list has only a subset of MQItem's fields. Use
-- exactly those fields, optionally supplementing them with real item data.
local mq = require('mq')
local liveLoot = require('lib.live_loot')
local M = {}
local attempts = {}
local retryMs = 2000
local missingFieldsWarned = false

local function ready()
    return liveLoot.mode() == 'advanced'
        and mq.TLO.Window('AdvancedLootWnd').Open() == true
        and mq.TLO.AdvLoot.LootInProgress() == false
        and not mq.TLO.Window('ConfirmationDialogBox').Open()
        and not mq.TLO.Window('LootWnd').Open()
        and not mq.TLO.Cursor()
end

local function readRow(list, index)
    local item
    if list == 'personal' then item = mq.TLO.AdvLoot.PList(index)
    else item = mq.TLO.AdvLoot.SList(index) end
    if not item then return end
    local id, name = item.ID(), item.Name()
    if not id or id <= 0 or not name or name == '' then return end
    local row = {
        list = list, index = index, id = id, name = name,
        lootID = item.LootID(), corpseID = item.CorpseID(),
        corpseName = item.CorpseName() or 'Unknown', icon = item.IconID() or 0,
        quantity = item.TotalQuantity(), noDrop = item.NoDrop(),
        stackable = item.Stackable(), maxStack = item.MaxStack(),
        managed = item.ActivelyManaged(),
        status = list == 'shared' and item.Status() or 'PERSONAL',
        selected = item.Need() or item.Greed() or item.No()
            or item.AlwaysNeed() or item.AlwaysGreed() or item.Never(),
    }
    -- Require the rebuilt MQ2Main TLO and a valid native row.
    if not row.lootID or not row.corpseID or not row.quantity or row.quantity < 1
        or row.noDrop == nil or row.stackable == nil or row.maxStack == nil
        or (row.stackable and row.maxStack < 1) then return end
    row.key = table.concat({list, row.lootID, id, row.corpseID, row.quantity, row.status or ''}, ':')
    return row
end

local function eligible(row)
    -- Shared selections are votes and must not be overwritten. Personal rows
    -- are already awarded loot; their saved Need/Greed flags do not mean that
    -- the item has been collected, so evaluate those rows using LNS rules.
    return row and row.managed == false and (row.list == 'personal'
        or (not row.selected and (row.status == 'ASKING' or row.status == 'CLICKROLL' or row.status == 'ROLLING')))
end

local function unchanged(row)
    if not ready() then return false end
    local current = readRow(row.list, row.index)
    return eligible(current) and current.key == row.key and current.noDrop == row.noDrop
        and current.stackable == row.stackable and current.maxStack == row.maxStack
end

function M.realItem(row)
    local item = mq.TLO.FindItem(row.id)
    if item.ID() == row.id then return item end
    item = mq.TLO.FindItemBank(row.id)
    if item.ID() == row.id then return item end
    if mq.TLO.Plugin('MQ2ItemDisplay').IsLoaded() then
        item = mq.TLO.DisplayItem('id ' .. row.id).Item
        if item.ID() == row.id then return item end
    end
end

function M.reset()
    attempts = {}
end

-- Each command may change either list. Never retain a UI row or index across
-- actions; the next iteration scans afresh. Retry unanswered rows periodically.
function M.process(limit, evaluate, allowed)
    if not ready() or not allowed() then return false end
    local ok, personalCount, sharedCount = pcall(function()
        return mq.TLO.AdvLoot.PRowCount(), mq.TLO.AdvLoot.SRowCount()
    end)
    if not ok or personalCount == nil or sharedCount == nil then
        if not missingFieldsWarned then
            print('LootNScoot: Advanced Loot row data unavailable. Restart MacroQuest with the updated MQ2Main.')
            missingFieldsWarned = true
        end
        return false
    end
    missingFieldsWarned = false
    local didWork = false
    for _ = 1, limit do
        if not ready() or not allowed() then break end
        local now = mq.gettime()
        for key, expiry in pairs(attempts) do
            if expiry <= now then attempts[key] = nil end
        end
        local acted = false
        for _, list in ipairs({'personal', 'shared'}) do
            local count
            if list == 'personal' then count = mq.TLO.AdvLoot.PRowCount()
            else count = mq.TLO.AdvLoot.SRowCount() end
            for index = 1, count or 0 do
                local row = readRow(list, index)
                if eligible(row) and not attempts[row.key] then
                    local action = evaluate(row)
                    attempts[row.key] = mq.gettime() + retryMs
                    if not allowed() or not unchanged(row) then return didWork end
                    if action then
                        mq.cmdf('/advloot %s %d %s', row.list, row.index, action)
                        didWork, acted = true, true
                        break
                    end
                end
            end
            if acted then break end
        end
        if not acted then break end
        -- Let EQ update/reorder the lists before issuing another action.
        mq.delay(250)
        mq.delay(1000, function() return mq.TLO.AdvLoot.LootInProgress() == false end)
    end
    return didWork
end

-- The list cannot tell us value, lore, wearability, etc. A stored rule may
-- still be usable with the native fields. Cached details are optional, not
-- fabricated; settings that require unavailable data defer to the player.
function M.nativeDecision(row, rule, classes, personal, cfg, myClass, count, freeSlots, details)
    if cfg.AlwaysAsk or not rule or rule == 'NULL' or rule == 'Ask' then return 'Ask' end
    if not personal and cfg.AlwaysEval and (rule == 'Ignore' or rule == 'Sell' or rule == 'Tribute') then return 'Ask' end
    if rule == 'Ignore' or rule == 'Destroy' then return rule end
    if row.noDrop or (details and (details.nodrop == 1 or details.notrade == 1)) then
        if not cfg.LootNoDrop then return 'Ignore' end
    end
    if cfg.StackableOnly and not row.stackable then return 'Ignore' end
    if (details and details.lore == 1) and count > 0 then return 'Ignore' end
    if (not details or details.lore == nil) and count > 0 then return 'Ask' end
    if rule == 'CanUse' or (cfg.CanWear and rule == 'Keep' and not personal) then return 'Ask' end
    local name = row.name or ''
    local keepSpell = not personal and cfg.KeepSpells and (name:match('^Spell: ') or name:match('^Song: '))
    local keepAug = not personal and cfg.LootAugments and details and details.augment == 1
    local quest = rule == 'Quest' or rule:match('^Quest|')
    if quest or (not personal and rule == 'Keep' and not keepSpell and not keepAug) then
        local allowed = (classes or 'All'):lower()
        if allowed ~= 'all' and allowed ~= 'none' and allowed ~= '' and not allowed:find(myClass, 1, true) then
            return 'Ignore'
        end
    end
    if quest then
        if not cfg.LootQuest then return 'Ignore' end
        local cap = tonumber(rule:match('^Quest|(%d+)$')) or cfg.QuestKeep or 1
        if count >= cap then return 'Ignore' end
        if count + row.quantity > cap then return 'Ask' end
        rule = 'Quest'
    end
    if not personal and not keepSpell and not keepAug and (rule == 'Sell' or rule == 'Tribute') then
        if details then
            local price = details.sell_value and details.sell_value / 1000
            local tribute = details.tribute_value
            if price == nil or tribute == nil then return 'Ask' end
            if (not row.stackable and price < cfg.MinSellPrice)
                or (row.stackable and price * row.maxStack < cfg.StackPlatValue) then rule = 'Ignore' end
            if tribute >= cfg.MinTributeValue and price < cfg.MinSellPrice then rule = 'Tribute' end
        elseif rule == 'Tribute' or cfg.MinSellPrice > 0 or cfg.StackPlatValue > 0 then
            return 'Ask'
        end
    end
    if not quest and (keepSpell or keepAug) then rule = 'Keep' end
    if rule == 'Ignore' then return rule end
    -- Without a real item we cannot calculate partial stack capacity, so only
    -- the available bag slots and native maximum stack size count.
    local capacity = math.max(0, freeSlots - cfg.SaveBagSlots) * (row.stackable and math.max(1, row.maxStack) or 1)
    if capacity < row.quantity then return 'Ask' end
    return rule
end

-- A shared vote is not an award. Sell/bank/tribute use Greed; Keep/Quest use
-- Need. Neither mode collects items solely to destroy them. Ask is manual.
function M.action(row, decision, shouldLoot)
    if decision == 'Ignore' or decision == 'Destroy' then
        return row.list == 'personal' and 'leave' or 'no'
    end
    if decision == 'Ask' or not shouldLoot[decision] then return nil end
    if row.list == 'personal' then return 'loot' end
    return (decision == 'Keep' or decision == 'Quest') and 'nd' or 'gd'
end

return M
