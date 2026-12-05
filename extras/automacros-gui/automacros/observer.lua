-- Native Actors snapshots. Fixed local TLO readers replace remote evaluation.
-- Consumers retain the existing field layout and freshness/identity checks.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read=tlo.str
local Bus=require('automacros.transport')
local M={hpQuery='autolua-hp',assistQuery='autolua-assist',killQuery='autolua-kill',killLastQuery='autolua-kill-last',
    travelQuery='autolua-travel',travelUndeadQuery='autolua-travel-undead',questQuery='autolua-quests',warDefenseQuery='autolua-war-defense',
    clrDefenseQuery='autolua-clr-defense',brdDefenseQuery='autolua-brd-defense'}
local sizes={[M.hpQuery]=4,[M.assistQuery]=6,[M.killQuery]=5,[M.killLastQuery]=6,[M.travelQuery]=6,[M.travelUndeadQuery]=6,[M.questQuery]=4,
    [M.warDefenseQuery]=5,[M.clrDefenseQuery]=5,[M.brdDefenseQuery]=5}
function M.snapshot(r,q)
    if not sizes[q] or read(TLO.Me.Zoning())=='TRUE' or read(TLO.Me.Hovering())=='TRUE' then return end
    local id=read(TLO.Me.ID());local epoch=read(TLO.Time.MillisecondsSinceEpoch())
    if (tonumber(id) or 0)<=0 or not tonumber(epoch) then return end
    local fields
    if q==M.hpQuery then fields={q,id,read(TLO.Me.PctHPs()),epoch}
    elseif q==M.assistQuery then fields={q,id,read(TLO.Target.ID()),read(TLO.Me.Combat()),read(TLO.Me.XTarget()),epoch}
    elseif q==M.killLastQuery then fields={q,id,read(TLO.Zone.ID()),tostring(r.killTarget or 0),tostring(r.killLast and r.killLast.id or 0),epoch}
    elseif q==M.killQuery then fields={q,id,read(TLO.Zone.ID()),tostring(r.killTarget or 0),epoch}
    elseif q==M.travelUndeadQuery then fields={q,id,read(TLO.Zone.ID()),read(TLO.Me.XTarget()),read(TLO.Me.Invis(2)()),epoch}
    elseif q==M.travelQuery then fields={q,id,read(TLO.Zone.ID()),read(TLO.Me.XTarget()),read(TLO.Me.Invis()),epoch}
    elseif q==M.questQuery then fields={q,r.character,r.quests and r.quests.encoded or '?',epoch}
    elseif q==M.warDefenseQuery then
        local name=r:get({},'meleemit')
        local learned,ready='0','FALSE'
        if type(name)=='string' and name~='NULL' and name:match("^[%w '%-%.]+$") then
            learned=read(TLO.Me.CombatAbility(name)());ready=read(TLO.Me.CombatAbilityReady(name)())
        end
        fields={q,id,learned,ready,epoch}
    elseif q==M.clrDefenseQuery then fields={q,id,read(TLO.Me.AltAbilityReady('Burst of Life')()),read(TLO.Me.AltAbilityReady('Divine Arbitration')()),epoch}
    elseif q==M.brdDefenseQuery then fields={q,id,read(TLO.Me.AltAbilityReady('Fierce Eye')()),read(TLO.Me.AltAbilityReady('Quick Time')()),epoch} end
    return fields
end
function M.drop(r,key) if r.observations then r.observations[key]=nil end end
function M.dropAll(r) r.observations={} end
local function valid(o,parts)
    if type(parts)~='table' or #parts~=sizes[o.query] or parts[1]~=o.query or not tonumber(parts[#parts]) then return false end
    for _,v in ipairs(parts) do if type(v)~='string' then return false end end
    return o.query==M.questQuery and parts[2]:lower()==o.expectedId:lower() or tonumber(parts[2])==o.expectedId
end
local function refresh(r,key,o,now)
    if now<(o.nextCheck or 0) then return end
    o.nextCheck=now+500
    -- Only one outstanding request per purpose; never accumulate queries
    -- to a stalled or disconnected client. Late replies are discarded.
    if o.pending and now-o.pending<1500 then return end
    o.serial=(o.serial or 0)+1;local serial=o.serial;o.pending=now
    local sent=Bus.send(r,o.peer,{kind='snapshot',query=o.query},function(p)
        if not r.observations or r.observations[key]~=o or o.serial~=serial then return end
        o.pending=nil
        if p and p.kind=='snapshot' and p.query==o.query and valid(o,p.fields) then
            o.value=p.fields;o.seenAt=mq.gettime()
        else o.value=nil;o.seenAt=nil end
    end)
    if not sent then o.pending=nil;o.value=nil;o.seenAt=nil end
end
function M.ensure(r,key,peer,query,expectedId)
    r.observations=r.observations or {}
    local identityValid=query==M.questQuery and type(expectedId)=='string' and expectedId:match('^[%w_%-]+$') or
        query~=M.questQuery and type(expectedId)=='number' and expectedId>0
    if not sizes[query] or type(peer)~='string' or not peer:match('^[%w_%-]+$') or not identityValid then M.drop(r,key);return end
    local o=r.observations[key]
    if not o or o.peer~=peer or o.query~=query or o.expectedId~=expectedId then
        o={peer=peer,query=query,expectedId=expectedId};r.observations[key]=o
    end
    refresh(r,key,o,mq.gettime())
end
function M.read(r,key)
    local o=r.observations and r.observations[key];if not o then return end
    local now=mq.gettime();refresh(r,key,o,now)
    if o.value and o.seenAt then
        local age=now-o.seenAt
        local epoch,remoteEpoch=tonumber(TLO.Time.MillisecondsSinceEpoch()),tonumber(o.value[#o.value])
        if epoch and remoteEpoch then
            local delta=epoch-remoteEpoch
            if delta < -2500 then return end
            age=math.max(age,delta)
        end
        if age<=2500 then
            if not o.live then o.live=true;r:trace('Actors observation live purpose='..key..' peer='..o.peer..' age_ms='..age) end
            return o.value,age
        end
    end
    if o.live then o.live=false;r:trace('Actors observation stale purpose='..key..' peer='..o.peer) end
end
return M
