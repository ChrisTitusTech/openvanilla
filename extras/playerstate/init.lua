local mq = require('mq')
local actors = require('actors')
local state = require('playerstate.state')
local json = require('playerstate.json')
local storage = require('playerstate.storage')
local mode = ...
-- Keep old collector shortcuts working; all instances now elect automatically.
assert(mode == nil or mode == 'collector', 'Usage: /lua run playerstate [collector]')
local collector, lock
local output = mq.configDir .. '/playerstate.json'
local function receive(message)
    local content = message.content
    if collector and type(content) == 'table' and content.kind == 'playerstate-v1' then
        collector.receive(content.state, os.time())
    end
end
local actor = actors.register('publisher', receive)
assert(actor, 'could not register playerstate mailbox')
local function elect()
    if collector then return end
    local candidate, err = storage.try_lock(output)
    assert(not err, err)
    if not candidate then return end
    lock = candidate
    collector = state.collector()
    local mailbox = assert(actors.register('collector', receive), 'could not register collector mailbox')
    actor:unregister()
    actor = mailbox
    print('playerstate: elected collector; output=' .. output)
end
local running = true
mq.bind('/playerstate', function(command)
    if command == 'stop' then running = false
    else print('playerstate: /playerstate stop; mode=' .. (collector and 'collector' or 'publisher')) end
end)
print('playerstate: automatic collector selection enabled')
while running do
    elect()
    local now = os.time()
    local sample = state.sample(mq, now)
    if sample then
        if collector then collector.receive(sample, now)
        else actor:send({mailbox = 'collector'}, {kind = 'playerstate-v1', state = sample}) end
    end
    if collector then
        local ok, err = storage.write(output, json.encode(collector.snapshot(now)))
        if not ok then
            print('playerstate: ' .. tostring(err))
            break
        end
    end
    mq.delay(10000)
end
actor:unregister()
mq.unbind('/playerstate')
if lock then storage.unlock(lock) end
