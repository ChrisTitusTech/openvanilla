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
    if id>0 and read(e..'.Type')=='NPC' and read(e..'.Dead')~='TRUE' and num(e..'.PctHPs')>0 then return id end
end
-- Named first, then lowest HP; use the published/assist target and a
-- deterministic ID tie-break to keep clients from oscillating.
function M.lowest(list,preferred)
    local best
    for _,mob in ipairs(list) do
        if not best or (mob.named and not best.named) or
            ((not mob.named)==(not best.named) and (mob.hp<best.hp or (mob.hp==best.hp and
            (mob.id==preferred or (best.id~=preferred and mob.id<best.id))))) then best=mob end
    end
    return best
end
-- Hold a damaged kill target within its priority tier. A named joining
-- the encounter overrides an ordinary target even after damage starts.
function M.choose(list,preferred)
    local best=M.lowest(list,preferred)
    for _,mob in ipairs(list) do
        if mob.id==preferred and mob.hp<100 and (not best.named or mob.named) then return mob end
    end
    return best
end
return M
