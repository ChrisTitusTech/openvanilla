local json = require('playerstate.json')
local M = {}
-- The local spawn can be the corpse while hovering after death.
local function characterName(name)
    return type(name)=='string' and name:gsub("'[sS] [cC][oO][rR][pP][sS][eE]$", '') or name
end

function M.sample(mq, now)
    if mq.TLO.MacroQuest.GameState() ~= 'INGAME' then return nil end
    local me = mq.TLO.Me
    local name, server = characterName(me.CleanName()), mq.TLO.EverQuest.Server()
    if not name or not server or not me.ID() or me.ID() == 0 then return nil end
    local group = {name}
    for i = 1, mq.TLO.Group.Members() or 0 do
        local member = mq.TLO.Group.Member(i).Name()
        if member then group[#group + 1] = member end
    end
    local corpses = {}
    -- Narrow the search, then check exact ownership to exclude similar names.
    local search = 'pccorpse ' .. name
    for i = 1, mq.TLO.SpawnCount(search)() or 0 do
        local corpse = mq.TLO.NearestSpawn(i .. ',' .. search)
        local corpse_name = corpse.CleanName()
        if corpse_name and corpse_name:lower() == (name .. "'s corpse"):lower() then
            corpses[#corpses + 1] = {
                id = corpse.ID(), name = corpse_name, x = corpse.X(), y = corpse.Y(),
                z = corpse.Z(), distance = corpse.Distance(),
            }
        end
    end
    local target
    if (mq.TLO.Target.ID() or 0) > 0 then
        target = {id = mq.TLO.Target.ID(), name = mq.TLO.Target.CleanName(),
            type = mq.TLO.Target.Type(), level = mq.TLO.Target.Level(),
            hp_pct = mq.TLO.Target.PctHPs()}
    end
    local combat = me.CombatState()
    return {
        character = name, server = server, class = me.Class.Name(), level = me.Level(),
        xp_pct = me.PctExp(),
        players_in_zone = mq.TLO.SpawnCount('pc')(),
        zone = mq.TLO.Zone.Name(), zone_short = mq.TLO.Zone.ShortName(),
        zone_id = mq.TLO.Zone.ID(), hp_pct = me.PctHPs(), mana_pct = me.PctMana(),
        endurance_pct = me.PctEndurance(), group = group, combat_status = combat,
        in_combat = combat == 'COMBAT', target = target,
        corpses = corpses, corpses_in_zone = #corpses, updated_at_epoch = now,
        updated_at = os.date('!%Y-%m-%dT%H:%M:%SZ', now),
    }
end

function M.collector()
    local characters = {}
    return {
        receive = function(state, now)
            if type(state) ~= 'table' or type(state.character) ~= 'string'
                or type(state.server) ~= 'string' then return end
            local name=characterName(state.character)
            if name=='' then return end
            if name~=state.character then
                local copy={}
                for k,v in pairs(state) do copy[k]=v end
                state=copy;state.character=name
            end
            state.received_at_epoch = now
            characters[state.server .. ':' .. state.character] = state
        end,
        snapshot = function(now)
            local result = json.array()
            for _, state in pairs(characters) do
                -- Keep disconnected clients visible, but never present them as live.
                local copy = {}
                for k, v in pairs(state) do copy[k] = v end
                copy.chat = nil -- Chat is encoded once in the combined, deduplicated feed.
                copy.stale = now - state.received_at_epoch > 30
                copy.group = json.array(state.group)
                copy.corpses = json.array(state.corpses)
                copy.target = state.target or json.null
                for _, key in ipairs({'hp_pct', 'mana_pct', 'endurance_pct', 'xp_pct'}) do
                    if copy[key] == nil then copy[key] = json.null end
                end
                result[#result + 1] = copy
            end
            table.sort(result, function(a, b)
                return a.server .. ':' .. a.character < b.server .. ':' .. b.character
            end)
            return {schema_version = 1, updated_at_epoch = now,
                updated_at = os.date('!%Y-%m-%dT%H:%M:%SZ', now), characters = result, chat = json.array(require('playerstate.chat').merge(characters))}
        end,
    }
end
return M
