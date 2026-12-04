local Bus=require('automacros.transport')
-- Shared, exact XYZ camp anchors and nonblocking return movement.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read,num,yes=tlo.str,tlo.number,tlo.yes
local Campfire=require('automacros.campfire')
local M={}
local function finite(v) return v and v==v and math.abs(v)<1000000 end
local function position()
    return tonumber(TLO.Me.Y()),tonumber(TLO.Me.X()),tonumber(TLO.Me.Z())
end
local function combat() return num(TLO.Me.XTarget())>0 or num(TLO.Me.XTarget(1).ID())>0 or yes(TLO.Me.Combat()) end
function M.stop(r)
    if r.campMovement=='nav' then r:command({},'/nav stop')
    elseif r.campMovement=='moveto' then r:command({},'/moveto off') end
    r.campMovement=nil
end
local function coordinates(r,y,x,z,zone)
    r.campAnchorSet=true
    r:set({},'AutoCampY',y);r:set({},'AutoCampX',x);r:set({},'AutoCampZ',z)
    r:set({},'AutoCampZone',zone)
end
function M.capture(r)
    local y,x,z=position()
    local zone=num(TLO.Zone.ID())
    if finite(y) and finite(x) and finite(z) and zone>0 then
        M.stop(r);r.pendingCamp=nil;r.campReturnPaused=nil;coordinates(r,y,x,z,zone)
        Campfire.queue(r,{y=y,x=x,z=z,zone=zone})
        return true
    end
    return false
end
local function publish(r,p)
    r.campReturnPaused=nil
    coordinates(r,p.y,p.x,p.z,p.zone)
    r:set({},'ReturnToCamp',1)
    r:set({},'FollowToonName','NULL');r:set({},'ChaseAssist',0)
    r:set({},'changetoini',1)
end
local function apply(r,p)
    M.stop(r)
    publish(r,p)
    if yes(TLO.AdvPath.Following()) then r:command({},'/afollow off') end
    if r.funcs.applycampanchor then r:call('applycampanchor',p.y,p.x,p.z,p.zone) end
    local msg=string.format('Camp anchor Y=%.3f X=%.3f Z=%.3f zone=%d',p.y,p.x,p.z,p.zone)
    r:log(msg);print('[AutoLua] '..msg)
    Campfire.queue(r,p)
end
function M.request(r,y,x,z,zone)
    y,x,z=tonumber(y),tonumber(x),tonumber(z)
    if zone==nil then zone=num(TLO.Zone.ID()) else zone=tonumber(zone) end
    if not (finite(y) and finite(x) and finite(z) and zone and zone>0 and zone==num(TLO.Zone.ID())) then
        print('[AutoLua] Usage: /autolua campcoords <Y> <X> <Z> [zone ID]; zone must match')
        return false
    end
    local p={y=y,x=x,z=z,zone=zone}
    if combat() or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) then
        -- Show the new group anchor and enable camp immediately, while
        -- initializing a missing monk anchor without resetting combat.
        -- Existing anchors and active pull state stay intact until safe.
        if not yes(TLO.Me.Hovering()) and not yes(TLO.Me.Zoning()) then
            publish(r,p)
            if r.funcs.applycampanchor then r:call('applycampanchor',y,x,z,zone,true) end
        end
        r.pendingCamp=p;r:log('Camp anchor queued until combat/zoning clears');return true
    end
    r.pendingCamp=nil
    apply(r,p);return true
end
-- The checkbox controls movement independently of the saved group anchor.
-- Explicit Set Group Camp Here / Camp off commands retain their existing semantics.
function M.setReturn(r,enabled)
    if enabled then
        local zone=r:get({},'AutoCampZone')
        if zone~=num(TLO.Zone.ID()) or not finite(r:get({},'AutoCampY')) or
           not finite(r:get({},'AutoCampX')) or not finite(r:get({},'AutoCampZ')) then
            r:call('bind_togglevariable','ReturnToCamp','1')
            return
        end
        if r.monk and not r.monk.camp then
            r:call('applycampanchor',r:get({},'AutoCampY'),r:get({},'AutoCampX'),r:get({},'AutoCampZ'),zone)
        end
    else
        M.stop(r)
        -- A published pending anchor remains the saved destination, but must
        -- not re-enable movement after the user unchecks Return to camp.
        if r.pendingCamp and r.monk then
            r.monk.camp={y=r.pendingCamp.y,x=r.pendingCamp.x,z=r.pendingCamp.z,zone=r.pendingCamp.zone}
        end
        r.pendingCamp=nil
        if r.funcs.pausereturntocamp then r:call('pausereturntocamp') end
    end
    r.campReturnPaused=not enabled or nil
    r:set({},'ReturnToCamp',enabled and 1 or 0)
    r:set({},'changetoini',1)
end
-- Preserve a valid anchor when return movement is enabled or paused by the checkbox.
-- In particular, the monk's pull camp may differ from its current position.
function M.reloadAnchor(r)
    if (r:get({},'ReturnToCamp')~=1 and not r.campReturnPaused) or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) or yes(TLO.Me.Dead()) then return end
    local p
    if r.pendingCamp then p=r.pendingCamp
    elseif r.monk then p=r.monk.camp
    else p={y=r:get({},'AutoCampY'),x=r:get({},'AutoCampX'),z=r:get({},'AutoCampZ'),zone=r:get({},'AutoCampZone')} end
    if p and finite(p.y) and finite(p.x) and finite(p.z) and p.zone and p.zone>0 and p.zone==num(TLO.Zone.ID()) then
        return {y=p.y,x=p.x,z=p.z,zone=p.zone,enabled=r:get({},'ReturnToCamp')}
    end
end
function M.decodeReload(arg)
    if type(arg)~='string' then return end
    local y,x,z,zone,enabled=arg:match('^camp=([^,]+),([^,]+),([^,]+),(%d+),([01])$')
    if not y then y,x,z,zone=arg:match('^camp=([^,]+),([^,]+),([^,]+),(%d+)$') end
    if y then return {y=y,x=x,z=z,zone=zone,enabled=tonumber(enabled) or 1} end
end
function M.restoreReload(r,p)
    -- Startup INI settings may still say camp on. Only a valid reload
    -- anchor should enable return-to-camp after the restart.
    if r:get({},'ReturnToCamp')~=0 then
        r:set({},'ReturnToCamp',0);r:set({},'changetoini',1)
    end
    local zone=tonumber(p.zone)
    if not zone or zone<=0 or zone~=num(TLO.Zone.ID()) or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) or yes(TLO.Me.Dead()) then
        r:log('Reload camp ignored: zone or character state changed');return
    end
    if M.request(r,p.y,p.x,p.z,zone) and p.enabled==0 then M.setReturn(r,false) end
end
function M.beforePulse(r)
    if r.campMovement and (combat() or yes(TLO.Me.Zoning()) or (r:get({},'ReturnToCamp') or 0)==0) then M.stop(r) end
    if r.pendingCamp and not combat() and not yes(TLO.Me.Zoning()) and not yes(TLO.Me.Hovering()) then
        local p=r.pendingCamp;r.pendingCamp=nil
        if p.zone==num(TLO.Zone.ID()) then apply(r,p)
        elseif r:get({},'AutoCampZone')==p.zone then
            r:set({},'ReturnToCamp',0);r:set({},'changetoini',1)
        end
    end
    Campfire.tick(r)
end
function M.shutdown(r)
    Campfire.cancel(r);M.stop(r)
end
function M.status(r)
    local msg=string.format('Camp anchor Y=%.3f X=%.3f Z=%.3f zone=%d enabled=%s radius=%s',
        r:get({},'AutoCampY') or 0,r:get({},'AutoCampX') or 0,r:get({},'AutoCampZ') or 0,
        r:get({},'AutoCampZone') or 0,tostring(r:get({},'ReturnToCamp')),tostring(r:get({},'AutoCampRadius')))
    r:log(msg);print('[AutoLua] '..msg)
end
function M.groupHere(r)
    local y,x,z=position();local zone=num(TLO.Zone.ID())
    if not (finite(y) and finite(x) and finite(z) and zone>0) then return end
    -- Apply locally even if Actors is unavailable. Use the same rounded
    -- coordinates on sender and peers; the peer-only command avoids a
    -- second local apply that could reset an active monk pull.
    y,x,z=tonumber(string.format('%.3f',y)),tonumber(string.format('%.3f',x)),tonumber(string.format('%.3f',z))
    if M.request(r,y,x,z,zone) then
        Bus.broadcast(r,'campcoords',{y,x,z,zone})
    end
end
function M.returnTick(r)
    -- The monk owns its pull/return navigation state separately.
    if r.monk then return end
    if r:get({},'ReturnToCamp')~=1 or r:get({},'AutoCampZone')~=num(TLO.Zone.ID()) or
        combat() or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) then M.stop(r);return end
    local follow=(r:get({},'FollowToonName') or 'NULL'):lower()
    if (follow~='null' and follow~='nullnullnullnullnull' and follow~='') or yes(TLO.AdvPath.Following()) then return end
    -- Stick left over from the macro's last encounter is not manual following.
    -- Never disable the saved camp because of ordinary combat movement.
    if yes(TLO.Stick.Active()) or read(TLO.Stick.Status())=='ON' then
        local targetType=read(TLO.Target.Type())
        if r.campStickOwned or targetType=='Corpse' or targetType=='NULL' then r:command({},'/stick off') end
        return
    end
    local y,x,z=position()
    if not (finite(y) and finite(x) and finite(z)) then return end
    local cy,cx,cz=r:get({},'AutoCampY'),r:get({},'AutoCampX'),r:get({},'AutoCampZ')
    if not (finite(cy) and finite(cx) and finite(cz)) then return end
    local dist=math.sqrt((y-cy)^2+(x-cx)^2+(z-cz)^2)
    if r.campMovement then
        if dist<=5 then M.stop(r);return end
        local active=r.campMovement=='nav' and yes(TLO.Navigation.Active()) or r.campMovement=='moveto' and yes(TLO.MoveTo.Moving())
        if active then return end
        r.campMovement=nil
    end
    -- Combat pursuit radius must not leave the group spread out after a fight.
    local returnRadius=math.min(20,r:get({},'AutoCampRadius') or 30)
    if dist<=returnRadius or dist>400 then return end
    if yes(TLO.Navigation.Active()) or yes(TLO.MoveTo.Moving()) or yes(TLO.Me.Moving()) then return end
    if num(TLO.Me.Casting.ID())>0 then
        if read(TLO.Me.Class.ShortName())=='BRD' and (r:get({},'castready') or 0)==0 then
            r:command({},'/stopcast')
        else return end
    end
    local now=mq.gettime();if now<(r.campNextMove or 0) then return end
    r.campNextMove=now+1500
    if yes(TLO.Me.Sitting()) then r:command({},'/stand');return end
    if yes(TLO.Navigation.MeshLoaded()) then
        r:command({},string.format('/nav loc %.3f %.3f %.3f distance=5',cy,cx,cz))
        r.campMovement='nav'
    elseif math.abs(z-cz)<=5 then
        r:command({},string.format('/moveto loc %.3f %.3f',cy,cx));r.campMovement='moveto'
    else
        r:logAction('camp-no-mesh','Camp return needs a navigation mesh for different Z coordinates');return
    end
    r:logAction('camp-return',string.format('Returning to camp Y=%.3f X=%.3f Z=%.3f distance=%.1f',cy,cx,cz,dist))
end
return M
