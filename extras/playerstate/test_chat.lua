package.path='extras/?.lua;extras/?/init.lua;'..package.path
local chat=require('playerstate.chat')
local function msg(channel,at) return {channel=channel,text='hello',at=at,zone=1} end
local states={}
for i=1,4 do states[i]={character='toon'..i,server='test',chat={msg('OOC',100),msg('OOC',101),msg('Tell',102)}} end
local merged=chat.merge(states)
assert(#merged==6,'two public messages plus four private tells')
states[4].chat={msg('OOC',110)}
assert(#chat.merge(states)==6,'later public repeat retained')
print('PASS cross-character public deduplication, repeated messages, private tells')
