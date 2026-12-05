-- Stable tank kill target, independent of temporary add-control targets.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read,num=tlo.str,tlo.number
local Obs=require('automacros.observer')
local M={}
local function tank()
    local assigned=num(TLO.Group.MainTank.ID())
    local fallback
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        local id=num(e.ID());local class=read(e.Class.ShortName())
        local name=read(e.Name())
        if id>0 and read(e.Mercenary())~='TRUE' and read(e.Offline())~='TRUE' and
            read(e.OtherZone())~='TRUE' and num(e.PctHPs())>0 and
            (class=='WAR' or class=='PAL' or class=='SHD') and name and name:match('^[%w_%-]+$') and name~='NULL' then
            local peer={id=id,name=name}
            if id==assigned then return peer end
            if not fallback or class=='WAR' then fallback=peer end
        end
    end
    return fallback
end
function M.publish(r,id)
    id=id or 0
    if r.killTarget~=id then
        r.killTarget=id;r:log('Group kill target id='..id)
    end
    if r.killTLORegistered==nil then
        r.killTLORegistered=type(mq.AddTopLevelObject)=='function' and
            mq.AddTopLevelObject('AutoLuaKillTarget',function(_) return 'int',r.killTarget or 0 end) or false
    end
end
-- During a Kill Last override, elect the same owner on every client.
-- Prefer the assigned tank, then a tank class, then the assigned assist,
-- then the lowest living group PC ID (including self for solo use).
function M.authority(r)
    local assigned=num(TLO.Group.MainTank.ID())
    local assist=num(TLO.Group.MainAssist.ID())
    local best
    local function add(id,name,class)
        if id<=0 or not name or not name:match('^[%w_%-]+$') or name=='NULL' then return end
        local rank=id==assigned and 0 or class=='WAR' and 1 or
            (class=='PAL' or class=='SHD') and 2 or id==assist and 3 or 4
        if not best or rank<best.rank or (rank==best.rank and id<best.id) then
            best={id=id,name=name,rank=rank}
        end
    end
    if num(TLO.Me.PctHPs())>0 and read(TLO.Me.Hovering())~='TRUE' then
        add(num(TLO.Me.ID()),r.character,read(TLO.Me.Class.ShortName()))
    end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        if read(e.Mercenary())~='TRUE' and read(e.Offline())~='TRUE' and
            read(e.OtherZone())~='TRUE' and read(e.Hovering())~='TRUE' and num(e.PctHPs())>0 then
            add(num(e.ID()),read(e.Name()),read(e.Class.ShortName()))
        end
    end
    return best
end
function M.remote(r)
    local deferred=M.deferred(r)
    local peer=deferred and M.authority(r) or tank()
    if deferred and peer and peer.id==num(TLO.Me.ID()) then return M.localChoice(r) end
    if not peer then Obs.drop(r,'killTarget');return deferred and 0 or nil end
    local query=deferred and Obs.killLastQuery or Obs.killQuery
    Obs.ensure(r,'killTarget',peer.name,query,peer.id)
    local payload=Obs.read(r,'killTarget')
    -- Zero is an intentional wait, not permission to fall back to a local
    -- choice. The owner must acknowledge this override before we resume DPS.
    if not payload or tonumber(payload[3])~=num(TLO.Zone.ID()) or
        (deferred and tonumber(payload[5])~=deferred) then return deferred and 0 or nil end
    local id=tonumber(payload[4]) or 0
    local e=TLO.Spawn('id '..id)
    if id>0 and read(e.Type())=='NPC' and read(e.Dead())~='TRUE' then return id end
    return deferred and 0 or nil
end
-- The tank owns the kill target. Temporary taunt targets are never published.
-- Prefer the lowest HP encounter NPC; keep the current focus on HP ties.
-- Spawn ID is the final tie-break so clients make the same choice.
function M.lowest(enemies, currentTargetId)
    local lowest
    for _, enemy in ipairs(enemies) do
        local lowerHealth = not lowest or enemy.hp < lowest.hp
        local sameHealth = lowest and enemy.hp == lowest.hp
        local keepCurrent = sameHealth and enemy.id == currentTargetId
        local stableTie = sameHealth and lowest.id ~= currentTargetId and enemy.id < lowest.id
        if lowerHealth or keepCurrent or stableTie then
            lowest = enemy
        end
    end
    return lowest
end

-- Session-only override; never retain spawn IDs after death or zoning.
function M.deferred(r)
    local d=r.killLast
    if not d then return nil end
    local e=TLO.Spawn('id '..d.id)
    if d.zone~=num(TLO.Zone.ID()) or read(e.Type())~='NPC' or read(e.Dead())=='TRUE' then
        r.killLast=nil;return nil
    end
    return d.id
end
-- Native XTarget.ID identifies the spawn; TargetType identifies the slot
-- role. A manually pinned NPC is not necessarily part of this encounter.
function M.encounterTargets()
    local list,seen={},{}
    local party={[num(TLO.Me.ID())]=true}
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        if read(e.OtherZone())~='TRUE' and read(e.Offline())~='TRUE' and num(e.PctHPs())>0 then
            local id=num(e.ID());if id>0 then party[id]=true end
        end
    end
    party[0]=nil
    for i=1,math.min(40,math.max(1,num(TLO.Me.XTargetSlots()),num(TLO.Me.XTarget()))) do
        local slot=TLO.Me.XTarget(i)
        local id=num(slot.ID())
        local e=TLO.Spawn('id '..id)
        local hostile=read(slot.TargetType())=='Auto Hater' or
            (read(e.Aggressive())=='TRUE' and party[num(e.TargetOfTarget.ID())])
        if id>0 and not seen[id] and hostile and read(e.Type())=='NPC' and
            read(e.Dead())~='TRUE' and read(e.Targetable())~='FALSE' and num(e.Distance())<=100 then
            seen[id]=true;list[#list+1]={id=id,hp=num(e.PctHPs())}
        end
    end
    return list,seen
end
function M.choose(enemies,currentTargetId,r)
    local deferred=r and M.deferred(r)
    if deferred then
        local owner=M.authority(r)
        if owner and owner.id~=num(TLO.Me.ID()) then
            local focus=M.remote(r)
            for _,e in ipairs(enemies) do if e.id==focus then return e end end
            return nil
        end
        local _,eligible=M.encounterTargets()
        local others,remaining={},{}
        for _,e in ipairs(enemies) do
            if eligible[e.id] then
                remaining[#remaining+1]=e
                if e.id~=deferred then others[#others+1]=e end
            end
        end
        return M.lowest(#others>0 and others or remaining,currentTargetId)
    end
    return M.lowest(enemies,currentTargetId)
end
function M.localChoice(r)
    local list=M.encounterTargets()
    local chosen=M.choose(list,r.killTarget or 0,r)
    return chosen and chosen.id or 0
end
function M.refresh(r)
    if not M.deferred(r) then return end
    local owner=M.authority(r)
    if owner and owner.id==num(TLO.Me.ID()) then M.publish(r,M.localChoice(r)) end
end
function M.preferred(r,id)
    if not M.deferred(r) then return id end
    return M.remote(r) or 0
end
function M.killLast(r,id,zone)
    id,zone=tonumber(id),tonumber(zone)
    if not id or id<=0 or id%1~=0 or zone~=num(TLO.Zone.ID()) then return false end
    local e=TLO.Spawn('id '..id)
    if read(e.Type())~='NPC' or read(e.Dead())=='TRUE' then return false end
    r.killLast={id=id,zone=zone}
    Obs.drop(r,'killTarget')
    M.refresh(r)
    local nextId=M.preferred(r,id)
    r:log('Kill Last id='..id)
    if nextId~=id then
        if r.warrior then r.warrior.threat=nil end
        local targeted=num(TLO.Target.ID())==id
        if num(TLO.Me.Casting.ID())>0 and
            ((r.activeCast and r.activeCast.targetId==id) or
                (targeted and read(TLO.Me.Class.ShortName())~='CLR')) then
            r:command({},'/stopcast')
            if r.casting and r.casting.spell then r.casting.outcome='CAST_INTERRUPTED' end
        end
        if targeted then
            r:command({},'/squelch /attack off')
            r:command({},'/stick off')
            r:set({},'autotargetid',nextId)
            if nextId>0 then r:command({},'/squelch /target id '..nextId) end
        end
    end
    return true
end
function M.groupKillLast(r,id)
    local zone=num(TLO.Zone.ID())
    if M.killLast(r,id,zone) then
        require('automacros.transport').broadcast(r,'killlast',{id,zone})
        return true
    end
    r:log('Kill Last requires a living NPC target')
    return false
end
return M
