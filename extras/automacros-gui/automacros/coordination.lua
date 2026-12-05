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
function M.remote(r)
    local peer=tank()
    if not peer then Obs.drop(r,'killTarget');return nil end
    Obs.ensure(r,'killTarget',peer.name,Obs.killQuery,peer.id)
    local payload=Obs.read(r,'killTarget')
    if not payload or tonumber(payload[3])~=num(TLO.Zone.ID()) then return nil end
    local id=tonumber(payload[4]) or 0
    local e=TLO.Spawn('id '..id)
    if id>0 and read(e.Type())=='NPC' and read(e.Dead())~='TRUE' then return M.preferred(r,id) end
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
function M.choose(enemies,currentTargetId,r)
    local deferred=r and M.deferred(r)
    if deferred then
        local others={}
        for _,e in ipairs(enemies) do if e.id~=deferred then others[#others+1]=e end end
        if #others>0 then return M.lowest(others,currentTargetId) end
    end
    return M.lowest(enemies,currentTargetId)
end
local function xtargets()
    local list,seen={},{}
    local count=num(TLO.Me.XTarget())
    for i=1,math.min(40,math.max(count,1,num(TLO.Me.XTargetSlots()))) do
        local id=num(TLO.Me.XTarget(i).ID())
        local e=TLO.Spawn('id '..id)
        if id>0 and not seen[id] and read(e.Type())=='NPC' and read(e.Dead())~='TRUE' then
            seen[id]=true;list[#list+1]={id=id,hp=num(e.PctHPs())}
        end
    end
    return list
end
-- Override stale assist heartbeats immediately after a group click.
function M.preferred(r,id)
    if id~=M.deferred(r) then return id end
    local chosen=M.choose(xtargets(),id,r)
    return chosen and chosen.id or id
end
function M.killLast(r,id,zone)
    id,zone=tonumber(id),tonumber(zone)
    if not id or id<=0 or id%1~=0 or zone~=num(TLO.Zone.ID()) then return false end
    local e=TLO.Spawn('id '..id)
    if read(e.Type())~='NPC' or read(e.Dead())=='TRUE' then return false end
    r.killLast={id=id,zone=zone}
    Obs.drop(r,'killTarget')
    local nextId=M.preferred(r,id)
    r:log('Kill Last id='..id)
    if nextId~=id then
        if r.warrior then r.warrior.threat=nil end
        if read(TLO.Me.Class.ShortName())=='WAR' then M.publish(r,nextId) end
        if num(TLO.Target.ID())==id then
            r:command({},'/squelch /attack off')
            r:command({},'/stick off')
            if num(TLO.Me.Casting.ID())>0 and
                ((r.activeCast and r.activeCast.targetId==id) or read(TLO.Me.Class.ShortName())~='CLR') then
                r:command({},'/stopcast')
            end
            r:set({},'autotargetid',nextId)
            r:command({},'/squelch /target id '..nextId)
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
