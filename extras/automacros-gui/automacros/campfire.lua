-- Create only the free Fellowship of Honor campsite, never replace a fire.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read,num,yes=tlo.str,tlo.number,tlo.yes
local M={}
-- Looked up on each use; a window object must not be kept across frames.
local function wnd() return TLO.Window('FellowshipWnd') end
local function child(name) return tlo.window(wnd().Child(name)) end
local function tab() return child('FP_Subwindows') end
local function list() return child('FP_CampsiteKitList') end
local kit='Fellowship of Honor'
local function position(e)
    local y,x,z=tonumber(e.Y()),tonumber(e.X()),tonumber(e.Z())
    if y and x and z then return {y=y,x=x,z=z} end
end
local function distance(a,b)
    return math.sqrt((a.y-b.y)^2+(a.x-b.x)^2+(a.z-b.z)^2)
end
local function roster(p)
    local me=read(TLO.Me.CleanName()):lower()
    local members,seen={},{}
    for i=0,math.min(5,num(TLO.Group.Members())) do
        local g=TLO.Group.Member(i)
        local name=i==0 and read(TLO.Me.CleanName()) or read(g.Name())
        local id=i==0 and num(TLO.Me.ID()) or num(g.ID())
        local e=i==0 and TLO.Me or TLO.Spawn('id '..id)
        local key=name:lower()
        if id>0 and name:match('^[%w_%-]+$') and key~='null' and not seen[key] and
            (i==0 or (not yes(g.Mercenary()) and not yes(g.Offline()) and
                not yes(g.OtherZone()) and read(e.Type())=='PC')) and
            num(e.PctHPs())>0 and not yes(e.Hovering()) and
            read(TLO.Me.Fellowship.Member(name).Name()):lower()==key then
            local pos=position(e)
            if pos then
                pos.name=key;members[#members+1]=pos;seen[key]=true
            end
        end
    end
    -- All clients rank the same eligible creators by name. Each only needs
    -- two other living fellowship PCs from their party within 50 units.
    local candidates={}
    for _,a in ipairs(members) do
        if distance(a,p)<=20 then
            local count=0
            for _,b in ipairs(members) do if distance(a,b)<=50 then count=count+1 end end
            if count>=3 then candidates[#candidates+1]=a.name end
        end
    end
    table.sort(candidates)
    for rank,name in ipairs(candidates) do if name==me then return rank end end
end
local function busy()
    return num(TLO.Me.XTarget())>0 or num(TLO.Me.XTarget(1).ID())>0 or yes(TLO.Me.Combat()) or
        read(TLO.Me.CombatState())=='COMBAT' or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) or
        yes(TLO.Me.Moving()) or yes(TLO.Navigation.Active()) or yes(TLO.MoveTo.Moving()) or
        yes(TLO.Me.Invis()) or read(TLO.Me.State())=='FEIGN'
end
function M.cancel(r,reason)
    local p=r.campfire
    if p and p.opened and yes(wnd().Open()) then r:command({},'/windowstate FellowshipWnd close') end
    r.campfire=nil;r.campfireHold=nil
    if p and reason then r:log('Campfire: '..reason) end
end
function M.queue(r,p)
    M.cancel(r)
    if num(TLO.Me.Fellowship.ID())<=0 then return end
    if yes(TLO.Me.Fellowship.Campfire()) then
        r:log('Campfire: existing fellowship campfire retained');return
    end
    local now=mq.gettime()
    r.campfire={y=p.y,x=p.x,z=p.z,zone=p.zone,created=now,expires=now+75000,nextCheck=now}
end
local function notify(r,control,action)
    r:command({},'/nomodkey /notify FellowshipWnd '..control..' '..action)
end
local function kitRow()
    for row=1,math.min(100,num(list().Items())) do
        if read(list().List(row..',2')())==kit then return row end
    end
end
function M.tick(r)
    local p=r.campfire
    if not p then return end
    if r:get({},'ReturnToCamp')~=1 or p.zone~=num(TLO.Zone.ID()) then M.cancel(r);return end
    if yes(TLO.Me.Fellowship.Campfire()) then
        M.cancel(r,p.stage=='confirm' and 'Fellowship of Honor created' or 'existing fellowship campfire retained')
        return
    end
    local now=mq.gettime()
    if now>=p.expires then M.cancel(r,'no eligible nearby group or creation timed out');return end
    if now<(p.nextCheck or 0) then return end
    p.nextCheck=now+300
    -- Fail closed on unknown campfire state or unrelated confirmation UI.
    if read(TLO.Me.Fellowship.Campfire())~='FALSE' or num(TLO.Me.Fellowship.ID())<=0 then
        M.cancel(r,'fellowship campfire state unavailable');return
    end
    local rank=roster(p)
    r.campfireHold=rank~=nil
    if not rank or busy() or yes(TLO.Window('ConfirmationDialogBox').Open()) then
        if p.stage then M.cancel(r,'creation interrupted by movement, combat or group change') end
        return
    end
    if not p.stage then
        -- Stagger redundant clients so a group camp broadcast does not cause
        -- everyone to click Create. A later eligible client can recover if
        -- the first client is not running AutoLua or the attempt failed.
        if now<p.created+(rank-1)*12000 then return end
        p.stage='tab';p.stageDeadline=now+8000
        if not yes(wnd().Open()) then
            p.opened=true;r:command({},'/windowstate FellowshipWnd open')
        end
        return
    end
    if now>=p.stageDeadline then M.cancel(r,'creation not confirmed');return end
    if not yes(wnd().Open()) then M.cancel(r,'fellowship window closed');return end
    if p.stage=='tab' then
        if num(tab().CurrentTabIndex())~=2 then notify(r,'FP_Subwindows','tabselect 2');p.nextCheck=now+500;return end
        notify(r,'FP_RefreshList','leftmouseup')
        p.stage='select';p.nextCheck=now+500
    elseif p.stage=='select' then
        local row=kitRow()
        if not row then return end
        notify(r,'FP_CampsiteKitList','listselect '..row)
        p.stage='create';p.nextCheck=now+500
    elseif p.stage=='create' then
        local row=kitRow()
        if not row or num(list().GetCurSel())~=row or num(tab().CurrentTabIndex())~=2 or
            not yes(child('FP_CreateCampsite').Enabled()) then return end
        -- This is the only creation click; eligibility, exact selection,
        -- and absence of an existing fire were rechecked on this pulse.
        notify(r,'FP_CreateCampsite','leftmouseup')
        p.stage='confirm';p.stageDeadline=now+5000
        r:log('Campfire: requested Fellowship of Honor')
    end
end
return M
