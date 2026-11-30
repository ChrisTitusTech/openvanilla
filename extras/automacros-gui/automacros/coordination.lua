-- Stable tank kill target, independent of temporary add-control targets.
local mq=require('mq')
local Obs=require('automacros.observer')
local M={}
local function read(e) return mq.parse('${'..e..'}') end
local function num(e) return tonumber(read(e)) or 0 end
local function tank()
    local assigned=num('Group.MainTank.ID')
    local fallback
    for i=1,math.min(5,num('Group.Members')) do
        local e='Group.Member['..i..']'
        local id=num(e..'.ID');local class=read(e..'.Class.ShortName')
        local name=read(e..'.Name')
        if id>0 and read(e..'.Mercenary')~='TRUE' and read(e..'.Offline')~='TRUE' and
            read(e..'.OtherZone')~='TRUE' and num(e..'.PctHPs')>0 and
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
    if not payload or tonumber(payload[3])~=num('Zone.ID') then return nil end
    local id=tonumber(payload[4]) or 0
    local e='Spawn[id '..id..']'
    if id>0 and read(e..'.Type')=='NPC' and read(e..'.Dead')~='TRUE' then return id end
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

function M.choose(enemies, currentTargetId)
    return M.lowest(enemies, currentTargetId)
end
return M
