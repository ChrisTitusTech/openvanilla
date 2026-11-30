package.path='extras/?.lua;extras/?/init.lua;'..package.path
local chat=require('playerstate.chat')
local function msg(channel,at) return {channel=channel,text='hello',at=at,zone=1} end
local states={}
for i=1,4 do states[i]={character='toon'..i,server='test',chat={msg('OOC',100),msg('OOC',101),msg('Tell',102)}} end
local merged=chat.merge(states)
assert(#merged==6,'two public messages plus four private tells')
states[4].chat={msg('OOC',110)}
assert(#chat.merge(states)==5,'delayed public copy deduplicated')
for _,channel in ipairs({'OOC','Shout','Yell'}) do
    local pair={{character='A',server='test',chat={msg(channel,100)}},
        {character='B',server='test',chat={msg(channel,115)}}}
    assert(#chat.merge(pair)==1,'15-second boundary deduplicates '..channel)
    pair[2].chat={msg(channel,116)}
    assert(#chat.merge(pair)==2,'outside 15 seconds retains '..channel)
    pair[2].character='A';pair[2].chat={msg(channel,101)}
    assert(#chat.merge(pair)==2,'same-recipient repeat retained '..channel)
end
print('PASS cross-character public deduplication, repeated messages, private tells')

local state=require('playerstate.state')
local json=require('playerstate.json')
local collector=state.collector()
collector.receive({character='Monk',server='test',group={},corpses={},chat={msg('Tell',100)},updated_at_epoch=100},100)
local snapshot=collector.snapshot(100)
assert(snapshot.characters[1].chat==nil,'raw chat must not leak into character JSON')
assert(#snapshot.chat==1 and snapshot.chat[1].channel=='Tell')
assert(json.encode(snapshot):find('hello',1,true),'nonempty tell snapshot encodes')
print('PASS nonempty tell collector JSON serialization')
