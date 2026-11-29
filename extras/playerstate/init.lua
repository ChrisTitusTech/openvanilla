local mq = require('mq')
local actors = require('actors')
local state = require('playerstate.state')
local json = require('playerstate.json')
local mode = ...
assert(mode == nil or mode == 'collector', 'Usage: /lua run playerstate [collector]')
local collector, storage, lock
local output = mq.configDir .. '/playerstate.json'
if mode == 'collector' then
    storage = require('playerstate.storage')
    lock = storage.lock(output)
    collector = state.collector()
end
local actor = actors.register(collector and 'collector' or 'publisher', function(message)
    local content = message.content
    if collector and type(content) == 'table' and content.kind == 'playerstate-v1' then
        collector.receive(content.state, os.time())
    end
end)
assert(actor, 'could not register playerstate mailbox')
local running = true
mq.bind('/playerstate', function(command)
    if command == 'stop' then running = false
    else print('playerstate: /playerstate stop; mode=' .. (mode or 'publisher')) end
end)
print('playerstate: ' .. (mode or 'publisher') .. (collector and '; output=' .. output or ''))
while running do
    local now = os.time()
    local sample = state.sample(mq, now)
    if sample then
        actor:send({mailbox = 'collector'}, {kind = 'playerstate-v1', state = sample})
        if collector then collector.receive(sample, now) end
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
-- Keep the OS lock alive for the entire collection loop.
if lock then lock = nil; collectgarbage('collect') end
