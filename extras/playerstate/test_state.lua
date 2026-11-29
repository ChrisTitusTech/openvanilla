-- Run from the repository root: luajit extras/playerstate/test_state.lua
package.path = './extras/?.lua;./extras/?/init.lua;' .. package.path
local state = require('playerstate.state')
local json = require('playerstate.json')
local function node(value, members)
    return setmetatable(members or {}, {__call = function() return value end})
end
local function spawn(name, id)
    return {ID = node(id), CleanName = node(name), X = node(1), Y = node(2),
        Z = node(3), Distance = node(4), Level = node(100), Type = node('NPC'), PctHPs = node(50)}
end
local corpses = {spawn("Tank's corpse", 10), spawn("Tankette's corpse", 11), spawn("Tank's corpse", 12)}
local game_state = 'INGAME'
local target = spawn('An enemy', 20)
local me = spawn('Tank', 1)
me.Class = {Name = node('Warrior')}
me.CombatState = node('COMBAT')
me.PctMana = node(nil)
me.PctEndurance = node(80)
local mq = {TLO = {
    MacroQuest = {GameState = function() return game_state end},
    EverQuest = {Server = node('test')}, Me = me, Target = target,
    Zone = {ID = node(1), Name = node('Some Zone'), ShortName = node('somezone')},
    Group = {Members = node(2), Member = function(i)
        return {Name = node(({'Healer', 'Merc'})[i])}
    end},
    SpawnCount = function(search) assert(search == 'pccorpse Tank'); return node(#corpses) end,
    NearestSpawn = function(search) return corpses[tonumber(search:match('^(%d+),'))] end,
}}
local sample = state.sample(mq, 100)
assert(sample.character == 'Tank' and sample.in_combat)
assert(#sample.group == 3 and sample.group[3] == 'Merc')
assert(sample.target.id == 20)
assert(sample.corpses_in_zone == 2 and sample.corpses[2].id == 12)
local collector = state.collector()
collector.receive(sample, 100)
local snapshot = collector.snapshot(130)
assert(not snapshot.characters[1].stale)
assert(collector.snapshot(131).characters[1].stale)
assert(snapshot.characters[1].stale == false) -- old snapshots remain stable
local second = state.sample(mq, 101)
second.server = 'other'
collector.receive(second, 101)
assert(#collector.snapshot(101).characters == 2) -- same name on two servers
collector.receive({}, 102)
target.ID = node(0)
mq.TLO.Group.Members = node(0)
corpses = {}
me.CombatState = node('RESTING')
sample = state.sample(mq, 103)
collector.receive(sample, 103)
local encoded = json.encode(collector.snapshot(103))
assert(encoded:find('"target":null', 1, true))
assert(encoded:find('"corpses":[]', 1, true))
assert(encoded:find('"mana_pct":null', 1, true))
assert(not sample.in_combat and #sample.group == 1)
game_state = 'CHARSELECT'
assert(state.sample(mq, 104) == nil)
assert(json.encode(json.array()) == '[]')
assert(json.encode('a\n"\\') == '"a\\u000a\\u0022\\u005c"')
assert(not pcall(json.encode, 0/0))
-- Exercise the entry point with a mocked MQ scheduler and Actors transport.
-- This verifies that each role samples once per interval and only the collector writes.
game_state = 'INGAME'
for _, mode in ipairs({'publisher', 'collector'}) do
    local stop, callback, sends, writes, registered = nil, nil, 0, 0, nil
    local unregistered, unbound = false, false
    mq.configDir = 'unused'
    mq.bind = function(_, fn) stop = fn end
    mq.unbind = function() unbound = true end
    mq.delay = function(ms) assert(ms == 10000); stop('stop') end
    package.loaded.mq = mq
    package.loaded.actors = {register = function(name, fn)
        registered, callback = name, fn
        return {
            send = function(_, header, content)
                assert(header.mailbox == 'collector')
                sends = sends + 1
                if mode == 'collector' then callback({content = content}) end
            end,
            unregister = function() unregistered = true end,
        }
    end}
    package.loaded['playerstate.storage'] = {
        lock = function() return {} end,
        write = function(_, content)
            writes = writes + 1
            assert(content:find('"character":"Tank"', 1, true))
            assert(content:find('"target":null', 1, true))
            return true
        end,
    }
    assert(loadfile('extras/playerstate/init.lua'))(mode == 'collector' and mode or nil)
    assert(sends == 1 and writes == (mode == 'collector' and 1 or 0))
    assert(registered == mode and unregistered and unbound)
end
print('playerstate sampling, ownership, grouping, nulls, isolation and stale-state checks passed')
