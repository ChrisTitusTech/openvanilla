-- Read-only DanNet subscriptions, with a changing heartbeat and explicit identity.
-- DanNet normally sends values only when changed, so a plain HP subscription
-- cannot distinguish unchanged HP from a stalled connection.
local mq=require('mq')
local M={}
M.hpQuery='String[autolua-hp|${Me.ID}|${Me.PctHPs}|${Time.MillisecondsSinceEpoch}]'
M.assistQuery='String[autolua-assist|${Me.ID}|${Target.ID}|${Me.Combat}|${Me.XTarget}|${Time.MillisecondsSinceEpoch}]'
M.killQuery='String[autolua-kill|${Me.ID}|${Zone.ID}|${AutoLuaKillTarget}|${Time.MillisecondsSinceEpoch}]'
M.travelQuery='String[autolua-travel|${Me.ID}|${Zone.ID}|${Me.XTarget}|${Me.Invis}|${Time.MillisecondsSinceEpoch}]'
M.questQuery='String[autolua-quests|${Me.CleanName}|${AutoLuaQuestState}|${Time.MillisecondsSinceEpoch}]'
-- The warrior publishes its exact learned/selected sustained defense.
M.warDefenseQuery='String[autolua-war-defense|${Me.ID}|${Me.CombatAbility[${AutoLuaWarDefense}]}|${Me.CombatAbilityReady[${AutoLuaWarDefense}]}|${Time.MillisecondsSinceEpoch}]'
M.clrDefenseQuery='String[autolua-clr-defense|${Me.ID}|${Me.AltAbilityReady[Burst of Life]}|${Me.AltAbilityReady[Divine Arbitration]}|${Time.MillisecondsSinceEpoch}]'
M.brdDefenseQuery='String[autolua-brd-defense|${Me.ID}|${Me.AltAbilityReady[Fierce Eye]}|${Me.AltAbilityReady[Quick Time]}|${Time.MillisecondsSinceEpoch}]'
local function get(peer,method,query)
    local ok,v=pcall(function()
        return mq.TLO.DanNet(peer)[method](query)()
    end)
    if ok then return v end
    return nil
end
local function escaped(query)
    -- DanNet documents this escape for deferring nested TLOs to the peer.
    return (query:gsub('%$%{', '$\\{'))
end
local function command(peer,query,drop)
    mq.cmd('/dobserve '..peer..' -q "'..escaped(query)..'"'..(drop and ' -drop' or ''))
end
function M.drop(r,key)
    local obs=r.observations and r.observations[key]
    if not obs then return end
    if get(obs.peer,'OSet',obs.query)==true then command(obs.peer,obs.query,true) end
    r.observations[key]=nil
end
function M.dropAll(r)
    if not r.observations then return end
    for key in pairs(r.observations) do M.drop(r,key) end
end
function M.ensure(r,key,peer,query,expectedId,multiPeer)
    r.observations=r.observations or {}
    local identityValid
    if query==M.questQuery then identityValid=type(expectedId)=='string' and expectedId:match('^[%w_%-]+$')
    else identityValid=type(expectedId)=='number' and expectedId>0 end
    if not peer or not peer:match('^[%w_%-]+$') or not identityValid then
        M.drop(r,key);return
    end
    r.observerScanned=r.observerScanned or {}
    if not multiPeer and not r.observerScanned[key] and mq.parse('${Plugin[MQ2DanNet].IsLoaded}')=='TRUE' then
        r.observerScanned[key]=true
        local own=peer:lower()
        local peers=mq.parse('${DanNet.Peers}') or ''
        for other in tostring(peers):gmatch('[^|]+') do
            local short=other:lower()
            local same=short==own or short:sub(-#own-1)=='_'..own
            if not same and other:match('^[%w_%-]+$') and get(other,'OSet',query)==true then
                command(other,query,true)
                r:log('DanNet old AutoLua observation dropped purpose='..key..' peer='..other)
            end
        end
    end
    local now=mq.gettime()
    local o=r.observations[key]
    if o and (o.peer~=peer or o.query~=query or o.expectedId~=expectedId) then
        M.drop(r,key);o=nil
    end
    if not o then
        o={peer=peer,query=query,expectedId=expectedId,stamp=tonumber(get(peer,'OReceived',query)) or 0,nextCheck=0}
        r.observations[key]=o
    end
    if now<o.nextCheck then return end
    o.nextCheck=now+3000
    if mq.parse('${Plugin[MQ2DanNet].IsLoaded}')~='TRUE' then return end
    local exists=get(peer,'OSet',query)
    if exists==nil then
        o.seenAt=nil;o.value=nil;return
    end
    if exists==false or exists==0 then
        o.seenAt=nil;o.value=nil
        o.stamp=tonumber(get(peer,'OReceived',query)) or 0
        command(peer,query,false)
        r:log('DanNet observe requested purpose='..key..' peer='..peer)
    end
end
function M.read(r,key)
    local o=r.observations and r.observations[key]
    if not o then return nil end
    local stamp=tonumber(get(o.peer,'OReceived',o.query)) or 0
    local now=mq.gettime()
    if stamp<=0 then
        if o.live then r:log('DanNet observation unavailable purpose='..key..' peer='..o.peer);o.live=false end
        o.seenAt=nil;o.value=nil;return nil
    end
    if stamp~=o.stamp then
        o.stamp=stamp
        local value=get(o.peer,'O',o.query)
        local parts={}
        if type(value)=='string' then
            for field in (value..'|'):gmatch('(.-)|') do parts[#parts+1]=field end
        end
        -- Identity protects against zoning and old data from a different spawn.
        local valid=(o.query==M.hpQuery and parts[1]=='autolua-hp' and #parts==4) or
                    (o.query==M.assistQuery and parts[1]=='autolua-assist' and #parts==6) or
                    (o.query==M.killQuery and parts[1]=='autolua-kill' and #parts==5) or
                    (o.query==M.travelQuery and parts[1]=='autolua-travel' and #parts==6) or
                    (o.query==M.questQuery and parts[1]=='autolua-quests' and #parts==4) or
                    (o.query==M.warDefenseQuery and parts[1]=='autolua-war-defense' and #parts==5) or
                    (o.query==M.clrDefenseQuery and parts[1]=='autolua-clr-defense' and #parts==5) or
                    (o.query==M.brdDefenseQuery and parts[1]=='autolua-brd-defense' and #parts==5)
        local identityMatches=o.query==M.questQuery and parts[2] and parts[2]:lower()==o.expectedId:lower() or
            tonumber(parts[2])==o.expectedId
        if not valid or not identityMatches or not tonumber(parts[#parts]) then
            o.value=nil;o.seenAt=nil;return nil
        end
        o.value=parts;o.seenAt=now
    end
    if o.value and o.seenAt then
        local age=now-o.seenAt
        local epoch=tonumber(mq.parse('${Time.MillisecondsSinceEpoch}'))
        local remoteEpoch=tonumber(o.value[#o.value])
        if epoch and remoteEpoch then
            local delta=epoch-remoteEpoch
            if delta < -2500 then return nil end
            age=math.max(age,delta)
        end
        if age<=2500 then
            if not o.live then
                o.live=true
                r:log('DanNet observation live purpose='..key..' peer='..o.peer..' age_ms='..age)
            end
            return o.value,age
        end
    end
    if o.live then r:log('DanNet observation stale purpose='..key..' peer='..o.peer);o.live=false end
    return nil
end
return M
