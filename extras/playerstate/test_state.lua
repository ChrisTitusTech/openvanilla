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
me.PctExp = node(42.75)
local mq = {TLO = {
    MacroQuest = {GameState = function() return game_state end},
    EverQuest = {Server = node('test')}, Me = me, Target = target,
    Zone = {ID = node(1), Name = node('Some Zone'), ShortName = node('somezone')},
    Group = {Members = node(2), Member = function(i)
        return {Name = node(({'Healer', 'Merc'})[i])}
    end},
    SpawnCount = function(search) if search == 'pc' then return node(4) end; assert(search == 'pccorpse Tank'); return node(#corpses) end,
    NearestSpawn = function(search) return corpses[tonumber(search:match('^(%d+),'))] end,
}}
local sample = state.sample(mq, 100)
assert(sample.character == 'Tank' and sample.in_combat)
assert(sample.xp_pct == 42.75)
assert(sample.players_in_zone == 4)
assert(#sample.group == 3 and sample.group[3] == 'Merc')
assert(sample.target.id == 20)
assert(sample.corpses_in_zone == 2 and sample.corpses[2].id == 12)
local collector = state.collector()
collector.receive(sample, 100)
local snapshot = collector.snapshot(130)
assert(not snapshot.characters[1].stale)
assert(snapshot.characters[1].xp_pct == 42.75)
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
me.PctExp = node(nil)
sample = state.sample(mq, 103)
collector.receive(sample, 103)
local encoded = json.encode(collector.snapshot(103))
assert(encoded:find('"target":null', 1, true))
assert(encoded:find('"corpses":[]', 1, true))
assert(encoded:find('"mana_pct":null', 1, true))
assert(encoded:find('"xp_pct":null', 1, true))
assert(not sample.in_combat and #sample.group == 1)
game_state = 'CHARSELECT'
assert(state.sample(mq, 104) == nil)
assert(json.encode(json.array()) == '[]')
assert(json.encode('a\n"\\') == '"a\\u000a\\u0022\\u005c"')
assert(not pcall(json.encode, 0/0))
-- Run independent entry points against one shared lock and Actors bus. Each
-- coroutine represents a client; yielding models the ten-second MQ scheduler.
game_state = 'INGAME'
local clients, owner = {}, nil
local function client(name, argument)
    local c = {name = name, mailboxes = {}, sends = 0, writes = 0, attempts = 0}
    clients[#clients + 1] = c
    local own_me = {}
    for key, value in pairs(me) do own_me[key] = value end
    own_me.CleanName = node(name)
    local own_tlo = {}
    for key, value in pairs(mq.TLO) do own_tlo[key] = value end
    own_tlo.Me = own_me
    own_tlo.SpawnCount = function() return node(0) end
    c.thread = coroutine.create(function()
        package.loaded.mq = {
            TLO = own_tlo, configDir = 'shared',
            event = function() end, unevent = function() end, doevents = function() end,
            bind = function(_, fn) c.stop = fn end,
            unbind = function() c.unbound = true end,
            delay = function(ms) assert(ms == 10000); coroutine.yield() end,
        }
        package.loaded.actors = {register = function(mailbox, callback)
            assert(not c.mailboxes[mailbox], 'duplicate mailbox')
            local actor = {
                callback = callback,
                unregister = function() c.mailboxes[mailbox] = nil end,
                send = function(_, header, content)
                    assert(header.mailbox == 'collector')
                    c.sends = c.sends + 1
                    for _, peer in ipairs(clients) do
                        local destination = peer.mailboxes.collector
                        if destination then destination.callback({content = content}) end
                    end
                end,
            }
            c.mailboxes[mailbox] = actor
            return actor
        end}
        package.loaded['playerstate.storage'] = {
            try_lock = function()
                c.attempts = c.attempts + 1
                if owner then return nil end
                owner = c
                return c
            end,
            unlock = function(handle) assert(handle == owner); owner = nil end,
            write = function(_, content)
                assert(owner == c, 'only the lock holder may write')
                c.writes = c.writes + 1
                c.output = content
                return true
            end,
        }
        assert(loadfile('extras/playerstate/init.lua'))(argument)
    end)
    return c
end
local function tick(c)
    local ok, err = coroutine.resume(c.thread)
    assert(ok, err)
end
local first, second, third = client('First'), client('Second', 'collector'), client('Third')
tick(first); tick(second); tick(third)
assert(owner == first and first.writes == 1 and first.sends == 0)
assert(second.writes == 0 and third.writes == 0 and second.sends == 1 and third.sends == 1)
tick(first)
assert(first.output:find('"character":"Second"', 1, true))
assert(first.output:find('"character":"Third"', 1, true))
assert(first.attempts == 1) -- the active collector does not retry election
first.stop('stop'); tick(first)
assert(owner == nil and first.unbound and next(first.mailboxes) == nil)
tick(second); tick(third)
assert(owner == second and second.writes == 1 and third.writes == 0)
assert(second.mailboxes.collector and not second.mailboxes.publisher)
tick(second)
assert(second.output:find('"character":"Third"', 1, true))
second.stop('stop'); tick(second)
tick(third)
assert(owner == third and third.writes == 1)
third.stop('stop'); tick(third)
assert(owner == nil)
print('playerstate sampling, ownership, grouping, nulls, isolation and stale-state checks passed')

-- Hovering exposes a corpse name; keep the living character identity.
me.CleanName=node("Tank's corpse")
local dead=state.sample(mq,200)
assert(dead.character=='Tank')
local deaths=state.collector()
deaths.receive(sample,199)
deaths.receive(dead,200)
assert(#deaths.snapshot(200).characters==1)
-- Older publishers must not create a second corpse card either.
local legacy={}
for k,v in pairs(dead) do legacy[k]=v end
legacy.character="Tank's corpse"
deaths.receive(legacy,201)
assert(#deaths.snapshot(201).characters==1)
assert(deaths.snapshot(201).characters[1].character=='Tank')
assert(legacy.character=="Tank's corpse")
print('PASS stable character identity during death')
