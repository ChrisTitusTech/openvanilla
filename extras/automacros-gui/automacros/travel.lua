local Bus=require('automacros.transport')
-- Session-scoped group travel. The character starting travel is the leader;
-- every receiving group member follows that character, never itself.
local mq=require('mq')
local Camp=require('automacros.camp')
local Coord=require('automacros.coordination')
local Obs=require('automacros.observer')
local M={}
local function read(e) return mq.parse('${'..e..'}') end
local function num(e) return tonumber(read(e)) or 0 end
local function yes(e) return read(e)=='TRUE' end
local function cmd(r,line) r:command({},line) end
local function combat() return num('Me.XTarget')>0 or num('Me.XTarget[1].ID')>0 or yes('Me.Combat') end
local function same(a,b) return a and b and a:lower()==b:lower() end
local function validName(name) return type(name)=='string' and name:match('^[%w_%-]+$') and name:lower()~='null' end
local function leaderId(name)
    for i=1,math.min(5,num('Group.Members')) do
        local e='Group.Member['..i..']'
        if same(read(e..'.Name'),name) and not yes(e..'.Mercenary') and not yes(e..'.Offline') and
            not yes(e..'.OtherZone') and not yes(e..'.Hovering') and num(e..'.PctHPs')>0 then
            return num(e..'.ID')
        end
    end
    return 0
end
local function stopFollow(r)
    if yes('Plugin[MQ2AdvPath].IsLoaded') then cmd(r,'/afollow off') end
end
local function clearFollow(r)
    r:set({},'FollowToonName','NULL');r:set({},'ChaseAssist',0);r:set({},'changetoini',1)
end
local function dropTravelObservations(r,t)
    for key in pairs(t and t.observationKeys or {}) do Obs.drop(r,key) end
end
local function suppressCombat(r,t)
    local now=mq.gettime()
    if yes('Plugin[MQ2Melee].IsLoaded') and yes('Melee.Enable') and now>=(t.nextMeleeStop or 0) then
        if yes('Melee.Combat') then cmd(r,'/melee reset') end
        cmd(r,'/melee off');t.nextMeleeStop=now+250
        r:logAction('travel-melee-off','Travel disabled MQ2Melee combat automation')
    end
    -- Other plugins, assist settings or keys can switch attack back on.
    -- Recheck throughout travel, including when an XTarget appears.
    if yes('Me.Combat') and now>=(t.nextAttackStop or 0) then
        cmd(r,'/squelch /attack off');t.nextAttackStop=now+250
        r:logAction('travel-attack-off','Travel suppressed auto-attack')
    end
    if (yes('Stick.Active') or read('Stick.Status')=='ON') and now>=(t.nextStickStop or 0) then
        cmd(r,'/stick off');t.nextStickStop=now+250
    end
end
local function start(r,t)
    if r.warrior then require('automacros.warrior').stopCampReturn(r) end
    if t.meleeWasEnabled==nil then t.meleeWasEnabled=yes('Melee.Enable') end
    r:dispatch('campoff');Camp.shutdown(r);clearFollow(r)
    if yes('Navigation.Active') then cmd(r,'/nav stop') end
    if yes('MoveTo.Moving') then cmd(r,'/moveto off') end
    suppressCombat(r,t)
    stopFollow(r)
    if read('Me.Class.ShortName')=='BRD' then
        cmd(r,'/stopsong')
        if r:get({},'castready')~=nil then r:set({},'castready',0) end
    elseif num('Me.Casting.ID')>0 then cmd(r,'/stopcast') end
    if read('Me.Class.ShortName')=='WAR' then Coord.publish(r,0) end
    t.phase='active';t.zone=num('Zone.ID');t.buffStage='selo';t.buffAt=mq.gettime()+1500;t.nextFollow=0
    r:log('Travel mode active: leader='..t.leader)
end
function M.on(r,leader)
    if not validName(leader) then return false end
    if not same(leader,r.character) then
        -- The group broadcast must name a real party member, including
        -- members currently in another zone. Never follow an arbitrary PC.
        local member=false
        for i=1,math.min(5,num('Group.Members')) do
            if same(read('Group.Member['..i..'].Name'),leader) and not yes('Group.Member['..i..'].Mercenary') then member=true;break end
        end
        if not member then r:log('Travel mode ignored: leader not in group');return false end
    end
    local old=r.travel
    if old and same(old.leader,leader) then return true end
    local autoPull=old and old.autoPull or r:get({},'AutoPull')
    r.travel={leader=leader,phase='pending',autoPull=autoPull,meleeWasEnabled=old and old.meleeWasEnabled}
    if autoPull~=nil then r:set({},'AutoPull',0);r:set({},'changetoini',1) end
    if old then dropTravelObservations(r,old);if old.phase=='active' then stopFollow(r) end end
    r:log('Travel mode requested: leader='..leader)
    M.tick(r)
    return true
end
function M.groupOn(r)
    if M.on(r,r.character) then Bus.broadcast(r,'travelon',{r.character}) end
end
local function finish(r,visible)
    local t=r.travel;r.travel=nil
    if t and t.phase=='active' and read('Me.Class.ShortName')~='WAR' then
        for i=1,math.min(5,num('Group.Members')) do
            local e='Group.Member['..i..']'
            if read(e..'.Class.ShortName')=='WAR' and leaderId(read(e..'.Name'))>0 then
                r.travelAssistWait=true;break
            end
        end
    end
    dropTravelObservations(r,t)
    stopFollow(r);clearFollow(r)
    if t and t.autoPull~=nil then r:set({},'AutoPull',t.autoPull);r:set({},'changetoini',1) end
    if t and t.meleeWasEnabled and yes('Plugin[MQ2Melee].IsLoaded') and not yes('Melee.Enable') then
        cmd(r,'/melee on')
    end
    if visible then cmd(r,'/makemevisible') end
    if t then r:log('Travel mode off') end
end
function M.off(r) finish(r,true) end
function M.groupOff(r)
    M.off(r);Bus.broadcast(r,'traveloff',{})
end
function M.shutdown(r) if r.travel then finish(r,false);return true end end
local function aa(r,name,fallback)
    local id=num('Me.AltAbility['..name..'].ID')
    if id<=0 and fallback then id=num('Me.AltAbility['..fallback..'].ID') end
    if id<=0 or (not yes('Me.AltAbilityReady['..name..']') and not yes('Me.AltAbilityReady['..id..']')) then return false end
    cmd(r,'/squelch /alt act '..id)
    r:log('Travel buff requested: '..name..' id='..id)
    return true
end
local function mountedCleric()
    for i=1,math.min(5,num('Group.Members')) do
        local e='Group.Member['..i..']'
        local id=num(e..'.ID')
        if id>0 and read(e..'.Class.ShortName')=='CLR' and not yes(e..'.OtherZone') and
            not yes(e..'.Offline') and not yes(e..'.Hovering') and num(e..'.PctHPs')>0 and
            num('Spawn[id '..id..'].Mount.ID')>0 then return true end
    end
    return false
end
local function stopOrdinarySong(r,t,now)
    if read('Me.Class.ShortName')~='BRD' or num('Me.Casting.ID')<=0 then return false end
    local spell=read('Me.Casting.Name')
    -- Only interrupt memorized songs, not a travel AA already casting.
    if not spell or spell=='NULL' or num('Me.Gem['..spell..']')<=0 then return false end
    if now>=(t.nextSongStop or 0) then
        cmd(r,'/stopsong');cmd(r,'/stopcast')
        t.nextSongStop=now+1000
    end
    return true
end
-- The bard can see other spawns' invisibility, but their XTarget lists
-- must come from their own clients. Require fresh, same-zone observations
-- from all living same-zone party PCs before refreshing group invisibility.
local function groupCloudStatus(r,t)
    local needs=not yes('Me.Invis')
    local clear=true;local keys={}
    for i=1,math.min(5,num('Group.Members')) do
        local e='Group.Member['..i..']'
        local id,name=num(e..'.ID'),read(e..'.Name')
        if id>0 and validName(name) and not yes(e..'.Mercenary') and not yes(e..'.Offline') and
            not yes(e..'.OtherZone') and not yes(e..'.Hovering') and num(e..'.PctHPs')>0 then
            local key='travel:'..name:lower();keys[key]=true
            Obs.ensure(r,key,name,Obs.travelQuery,id,true)
            local observed=Obs.read(r,key)
            if not observed or tonumber(observed[3])~=num('Zone.ID') or tonumber(observed[4])~=0 or
                yes(e..'.Aggressive') then clear=false end
            if read('Spawn[id '..id..'].Invis')=='FALSE' or (observed and observed[5]=='FALSE') then needs=true end
        end
    end
    for key in pairs(t.observationKeys or {}) do if not keys[key] then Obs.drop(r,key) end end
    t.observationKeys=keys
    return needs,clear
end
local function buffs(r,t,now)
    if read('Me.Class.ShortName')~='BRD' or now<t.buffAt or num('Me.Casting.ID')>0 then return end
    if t.buffStage=='selo' then
        -- Speed first, then group invisibility; do not break fresh invis
        -- by scheduling ordinary combat/downtime songs during travel.
        -- A late cleric can still be finishing a cast when the leader
        -- starts travel. Wait until the mount is actually gone.
        if mountedCleric() then
            r:logAction('travel-selo-wait','Travel Selo waiting for cleric to dismount')
            t.buffAt=now+500;return
        end
        aa(r,"Selo's Sonata",3704)
        t.buffStage='cloud';t.buffAt=now+750
    else
        local needs,clear=groupCloudStatus(r,t)
        if t.buffStage=='cloud' or needs then
            if clear and aa(r,"Shauri's Sonorous Clouding") then
                t.buffStage='done';t.buffAt=now+5000;return
            end
            if not clear then r:logAction('travel-cloud-wait','Travel Clouding waiting for clear group XTargets') end
        end
        t.buffAt=now+1000
    end
end
function M.tick(r)
    local t=r.travel
    if not t then
        if r.travelAssistWait then
            if combat() and not Coord.remote(r) then return true end
            r.travelAssistWait=nil
        end
        return false
    end
    if t.phase=='pending' then
        if combat() or yes('Me.Zoning') or yes('Me.Hovering') or yes('Me.Dead') or num('Me.PctHPs')<=0 then return false end
        start(r,t)
    elseif r:get({},'ReturnToCamp')==1 then
        -- A new explicit camp replaces travel, rather than fighting the
        -- follow controller or remaining invisible at the destination.
        M.off(r);return false
    end
    if yes('Me.Zoning') or yes('Me.Hovering') or yes('Me.Dead') or read('Me.State')=='FEIGN' or yes('Me.Feigning') then return true end
    if combat() then
        -- Release travel before the class pulse so the tank can acquire
        -- the encounter immediately. Peers resume their normal tank assist.
        M.groupOff(r)
        return M.tick(r)
    end
    suppressCombat(r,t)
    local zone=num('Zone.ID');local now=mq.gettime()
    if zone~=t.zone then
        stopFollow(r);dropTravelObservations(r,t);t.observationKeys=nil
        t.zone=zone;t.followId=nil;t.nextFollow=0;t.buffStage='selo';t.buffAt=now+1500
    end
    if stopOrdinarySong(r,t,now) then return true end
    if read('Me.Class.ShortName')=='CLR' and num('Me.Mount.ID')>0 then
        -- Travel bypasses the cleric rotation (including its normal
        -- dismount checks). Do not follow or remount until travel ends.
        if now>=(t.nextDismount or 0) then
            cmd(r,'/dismount');t.nextDismount=now+1000
            r:logAction('travel-dismount','Travel dismount requested')
        end
        return true
    end
    if not yes('Me.Standing') then
        if now>=(t.nextStand or 0) then cmd(r,'/stand');t.nextStand=now+1000 end
        return true
    end
    buffs(r,t,now)
    if same(t.leader,r.character) then return true end
    local id=leaderId(t.leader)
    if id<=0 then
        if yes('AdvPath.Following') then stopFollow(r) end
        t.followId=nil;return true
    end
    if yes('Navigation.Active') or yes('MoveTo.Moving') or yes('Stick.Active') or read('Stick.Status')=='ON' then return true end
    local monitored=num('AdvPath.Monitor.ID')
    if yes('AdvPath.Following') and (monitored==id or (monitored==0 and t.followId==id)) then return true end
    if now>=(t.nextFollow or 0) and num('Me.Casting.ID')==0 and yes('Plugin[MQ2AdvPath].IsLoaded') then
        cmd(r,'/afollow spawn '..id);t.followId=id;t.nextFollow=now+2000
        r:log('Travel following '..t.leader..' id='..id)
    end
    return true
end
return M
