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
local chat={}
local events={}
local function capture(channel)
    return function(line, speaker)
        if channel == 'Shout' and not mq.TLO.Spawn('pc =' .. tostring(speaker)).ID() then return end
        chat[#chat+1]={channel=channel,text=line:sub(1,2048),at=os.time(),zone=mq.TLO.Zone.ID()}
        while #chat>100 do table.remove(chat,1) end
    end
end
for _,entry in ipairs({{'Tell',"#1# tells you, '#2#'"},{'OOC',"#1# says out of character, '#2#'"},
    {'Guild',"#1# tells the guild, '#2#'"}, {'GuildSelf',"You say to your guild, '#1#'"},
    {'Shout',"#1# shouts, '#2#'"},{'Yell','#1# yells for help#*#'}}) do
    local name='playerstate_chat_'..entry[1]
    mq.event(name,entry[2],capture(entry[1] == 'GuildSelf' and 'Guild' or entry[1]));events[#events+1]=name
end
local running = true
mq.bind('/playerstate', function(command)
    if command == 'stop' then running = false
    else print('playerstate: /playerstate stop; mode=' .. (collector and 'collector' or 'publisher')) end
end)
print('playerstate: automatic collector selection enabled')
while running do
    mq.doevents()
    local path = mq.configDir .. '/playerstate-tells/' .. mq.TLO.EverQuest.Server() .. '-' .. mq.TLO.Me.CleanName() .. '.tell'
    local file = io.open(path, 'rb')
    if file then
        local expires, recipient, message = tonumber(file:read('*l')), file:read('*l'), file:read('*a')
        file:close()
        os.remove(path)
        if expires and expires >= os.time() and recipient and recipient:match('^[%a][%w_.]*$')
            and message and #message <= 500 and not message:find('%c') then
            mq.cmd('/tell ' .. recipient .. ' ' .. message)
        end
    end
    elect()
    local now = os.time()
    local sample = state.sample(mq, now)
    if sample then
        sample.chat=chat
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
for _,name in ipairs(events) do mq.unevent(name) end
actor:unregister()
mq.unbind('/playerstate')
if lock then storage.unlock(lock) end
