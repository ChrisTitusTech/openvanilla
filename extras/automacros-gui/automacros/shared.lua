local Bus=require('automacros.transport')
-- Generated from auto_subs.inc; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local Camp=require('automacros.camp')
local Travel=require('automacros.travel')
local Quests=require('automacros.quests')
local Buffs=require('automacros.buffs')
local M = {}
M.events = {}
M.binds = {}
M.chat = {}

M.events[#M.events+1] = {[=[camping]=], [=[#*#seconds to prepare your camp.]=]}
M.events[#M.events+1] = {[=[gainsomething]=], [=[#*#You have gained|#1#|]=]}
M.events[#M.events+1] = {[=[taskupdate]=], [=[#*#Your task |#1#| has been updated#*#]=]}
M.events[#M.events+1] = {[=[zoned]=], [=[LOADING, PLEASE WAIT#*#]=]}
M.events[#M.events+1] = {[=[zoned]=], [=[You have entered#*#]=]}
M.binds[ [=[backoff]=] ] = [=[bind_backoff]=]
M.binds[ [=[campfire]=] ] = [=[bind_campfire]=]
M.binds[ [=[changevarint]=] ] = [=[bind_changevarint]=]
M.binds[ [=[togglevariable]=] ] = [=[bind_togglevariable]=]
M.binds.campcoords='bind_campcoords'
M.binds.campstatus='bind_campstatus'
M.binds.groupcamphere='bind_groupcamphere'
M.binds.groupcampoff='bind_groupcampoff'
M.binds.travelon='bind_travelon'
M.binds.traveloff='bind_traveloff'
M.binds.grouptravelon='bind_grouptravelon'
M.binds.grouptraveloff='bind_grouptraveloff'
M.binds.mimicoff='bind_mimicoff'
function M.bind_mimicoff(r) Quests.setMimic(r,false) end
function M.bind_campcoords(r,...) return Camp.request(r,...) end
function M.bind_campstatus(r) Camp.status(r) end
function M.bind_groupcamphere(r) Camp.groupHere(r) end
function M.bind_groupcampoff(r)
    r:dispatch('campoff');Bus.broadcast(r,'campoff',{})
end
function M.bind_travelon(r,leader) return Travel.on(r,leader) end
function M.bind_traveloff(r) Travel.groupOff(r) end
function M.bind_grouptravelon(r) Travel.groupOn(r) end
function M.bind_grouptraveloff(r) Travel.groupOff(r) end
function M.aliassetup(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/squelch /alias /camphere       /togglevariable ReturnToCamp]=])
    r:command(s, [=[/noparse /alias /campoff	    /togglevariable ReturnToCamp 0]=])
    r:command(s, [=[/squelch /alias /campradius     /changevarint General CampRadius]=])
    r:command(s, [=[/squelch /alias /chase          /togglevariable ChaseAssist]=])
    r:command(s, [=[/squelch /alias /chaseoff       /changevarint General ChaseAssist 0]=])
    r:command(s, [=[/squelch /alias /chaseon        /changevarint General ChaseAssist 1]=])
    r:command(s, [=[/squelch /alias /meleeon        /togglevariable UseMelee 1]=])
    r:command(s, [=[/squelch /alias /meleeoff       /togglevariable UseMelee 0]=])
    r:command(s, [=[/squelch /alias /mezon          /changevarint Mez MezOn]=])
    r:command(s, [=[/squelch /alias /mezoff         /changevarint Mez MezOn 0]=])
    r:command(s, [=[/squelch /alias /slowon         /togglevariable UseSlow 1]=])
    r:command(s, [=[/squelch /alias /slowoff        /togglevariable UseSlow 0]=])
    r:command(s, [=[/noparse /alias /acverbose /togglevariable acverbose]=])
    r:command(s, [=[/squelch /alias /returntocamp   /togglevariable ReturnToCamp]=])
    r:command(s, [=[/noparse /alias /instantrelease /togglevariable InstantRelease]=])
    r:command(s, [=[/noparse /alias /usefellowship 	/togglevariable UseFellowship]=])
    do return nil end
end

function M.varsetup(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[autotargetid	int outer 0]=])
    r:declare(s, [=[sittimer		timer outer 0]=])
    r:declare(s, [=[enablesit		int outer 0]=])
    r:declare(s, [=[ReturnToCamp	int outer 0]=])
    r:declare(s, [=[AutoCampRadius	int outer 30]=])
    r:declare(s, [=[AutoCampX		float outer ${Me.X}]=])
    r:declare(s, [=[AutoCampY		float outer ${Me.Y}]=])
    r:declare(s, [=[AutoCampZ		float outer ${Me.Z}]=])
    r:declare(s, [=[AutoCampZone	int outer ${Zone.ID}]=])
    r:declare(s, [=[changetoini	int outer 0]=])
    r:declare(s, [=[targetcleartimer	timer outer 0]=])
    r:declare(s, [=[numoftargets	int outer 0]=])
    r:declare(s, [=[ChaseAssist	int outer 0]=])
    r:declare(s, [=[IniFileName     string outer automacros/Auto_Player_${Me.CleanName}.ini]=])
    r:declare(s, [=[spellmisc int outer ${Me.NumGems}]=])
    r:declare(s, [=[spellslots int outer ${Math.Calc[${spellmisc}-1]}]=])
    r:invoke(s, [=[loadini]=], [=[General acverbose int 0]=])
    r:command(s, [=[/echo -----Auto ${Me.Class} LOADING------]=])
    if r:condition(s, [=[${Me.XTarget[1].TargetType.NotEqual[Auto Hater]}]=]) then
        r:command(s, [=[/echo Extended Target 1 HAS TO BE SET TO Auto Hater]=])
        r:command(s, [=[/xtarget set 1 Autohater]=])
        r:command(s, [=[/echo Set Extended Target 1 to Auto]=])
    end
    -- -Check for loaded plugins
    r:invoke(s, [=[checkplugin]=], [=[MQ2Cast]=])
    r:invoke(s, [=[checkplugin]=], [=[MQ2Exchange]=])
    r:invoke(s, [=[checkplugin]=], [=[MQ2Rez]=])
    r:invoke(s, [=[checkplugin]=], [=[MQ2AdvPath]=])
    r:invoke(s, [=[checkplugin]=], [=[MQ2MoveUtils]=])
    local dps=r:expand(s,'${Lua.Script[mydps].Status}')
    if dps~='RUNNING' and dps~='PAUSED' and dps~='STARTING' then
        r:command(s,'/lua run mydps start')
        r:log('Starting MyDPS damage meter')
    end
    -- Enable acceptance without changing the character's minimum rez
    -- percentage or release-to-bind policy.
    if r:condition(s, [=[${Plugin[MQ2Rez].IsLoaded} && !${Rez.Accept}]=]) then
        r:command(s, [=[/rez accept on]=])
    end
    if r:condition(s, [=[${Me.Class.ShortName.Equal[BRD]} && ${Plugin[MQ2Twist].IsLoaded}]=]) then
        r:command(s, [=[/echo Auto-BRD controls its own songs. Stop/unload MQ2Twist before starting this macro.]=])
        r:command(s, [=[/endmacro]=])
    end
    do return nil end
    -- ------------------------KissAssist Alias 9.2.4 Updates-----------------------
    -- ----------------------------------------------------------------------------
    -- SUB: Bind Change Var Int resets various interger settings from ini file
    -- ----------------------------------------------------------------------------
end

function M.bind_changevarint(r, ...)
    local s = r:frame({{[=[ISection]=], [=[string]=]}, {[=[IName]=], [=[string]=]}, {[=[IVar]=], [=[int]=]}}, ...)
    r:command(s, [=[/docommand /varset changetoini 1]=])
    -- ChaseAssist Var Set
    if r:condition(s, [=[${IName.Equal[ChaseAssist]} && ${IVar}==1 &&${Target.Type.Equal[PC]}]=]) then
        r:command(s, [=[/docommand /varset FollowToonName ${Target.Name}]=])
        r:command(s, [=[/echo Following ${If[${FollowToonName.Equal[NULL ]},OFF,${FollowToonName}]}]=])
    elseif r:condition(s, [=[${IName.Equal[ChaseAssist]} && ${IVar}==0]=]) then
        r:assign(s, [=[FollowToonName NULL]=], false)
        r:command(s, [=[/echo Following OFF]=])
        if r:condition(s, [=[${AdvPath.Following}]=]) then
            r:command(s, [=[/docommand /afollow off]=])
        end
    end
    -- Camp Radius Set
    if r:condition(s, [=[${IName.Equal[CampRadius]} && ${IVar}>=20 && ${IVar}<=100]=]) then
        r:assign(s, [=[AutoCampRadius ${IVar}]=], false)
        r:command(s, [=[/echo Camp Radius set to ${IVar}]=])
    elseif r:condition(s, [=[${IName.Equal[CampRadius]} && (${IVar}<20 || ${IVar}>100)]=]) then
        r:command(s, [=[/echo Invalid Camp Radius - Set between 20-100 units]=])
    end
    -- Mez Var Change
    if r:condition(s, [=[${IName.Equal[MezOn]} && ${IVar}!=0]=]) then
        r:assign(s, [=[UseMez 1]=], false)
        r:command(s, [=[/echo Mez is now On]=])
    elseif r:condition(s, [=[${IName.Equal[MezOn]} && ${IVar}!=1]=]) then
        r:assign(s, [=[UseMez 0]=], false)
        r:command(s, [=[/echo Mez is now Off]=])
    end
    do return nil end
    -- -------------------------------------------------------------------------------------
    -- SUB: Bind_ToggleVariable  Check whenever the player is changing any variable via /echo
    -- -------------------------------------------------------------------------------------
end

function M.bind_togglevariable(r, ...)
    local s = r:frame({{[=[Command]=], [=[string]=]}, {[=[Command2]=], [=[string]=]}, {[=[Command3]=], [=[string]=]}}, ...)
    r:declare(s, [=[i int local]=])
    r:declare(s, [=[OnOff string local NULL]=])
    -- Toggle Variables & Set Variables
    if r:condition(s, [=[${Defined[${Command}]}]=]) then
        if r:condition(s, [=[${Command2.Length} && ${Command2.NotEqual[null]}]=]) then
            if r:condition(s, [=[${Select[${Command2},0,off]}]=]) then
                r:assign(s, [=[${Command} 0]=], false)
                r:assign(s, [=[OnOff Off]=], false)
            elseif r:condition(s, [=[${Select[${Command2},1,on]}]=]) then
                r:assign(s, [=[${Command} 1]=], false)
                r:assign(s, [=[OnOff On]=], false)
            end
        elseif r:condition(s, [=[${${Command}}]=]) then
            r:assign(s, [=[${Command} 0]=], false)
            r:assign(s, [=[OnOff Off]=], false)
        else
            r:assign(s, [=[${Command} 1]=], false)
            r:assign(s, [=[OnOff On]=], false)
        end
        r:command(s, [=[/docommand /varset changetoini 1]=])
        -- Camp Toggle
        if r:condition(s, [=[${Command.Equal[ReturnToCamp]} && ${OnOff.Equal[on]} ]=]) then
            r:command(s, [=[/echo Camp turned ON]=])
            r:command(s, [=[/docommand /varset ReturnToCamp 1]=])
            Camp.capture(r)
        elseif r:condition(s, [=[${Command.Equal[ReturnToCamp]} && ${OnOff.Equal[off]}]=]) then
            r:command(s, [=[/echo Turning ALL Camp settings to OFF]=])
            r:command(s, [=[/docommand /varset ReturnToCamp 0]=])
            r.pendingCamp=nil;r.campReturnPaused=nil;Camp.stop(r)
        end
        -- Chase Toon Toggle
        if r:condition(s, [=[${Command.Equal[ChaseAssist]} && ${OnOff.Equal[on]} &&${Target.Type.Equal[PC]}]=]) then
            r:command(s, [=[/docommand /varset FollowToonName ${Target.Name}]=])
            r:command(s, [=[/echo Following ${If[${FollowToonName.Equal[NULL ]},OFF,${FollowToonName}]}]=])
        elseif r:condition(s, [=[${Command.Equal[ChaseAssist]} && ${OnOff.Equal[off]}]=]) then
            r:assign(s, [=[FollowToonName NULL]=], false)
            r:command(s, [=[/echo Following OFF]=])
            if r:condition(s, [=[${AdvPath.Following}]=]) then
                r:command(s, [=[/docommand /afollow off]=])
            end
        end
        -- Melee Toggle
        if r:condition(s, [=[${Command.Equal[UseMelee]} && ${OnOff.Equal[on]} ]=]) then
            r:assign(s, [=[UseMelee 1]=], false)
        elseif r:condition(s, [=[${Command.Equal[UseMelee]} && ${OnOff.Equal[off]}]=]) then
            r:assign(s, [=[UseMelee 0]=], false)
            if r:condition(s, [=[${Me.Combat}]=]) then
                r:command(s, [=[/attack off]=])
            end
            if r:condition(s, [=[${Stick.Active}]=]) then
                r:command(s, [=[/stick off]=])
            end
        end
        -- Slow Toggle
        if r:condition(s, [=[${Command.Equal[UseSlow]} && ${OnOff.Equal[on]} ]=]) then
            r:assign(s, [=[UseSlow 1]=], false)
        elseif r:condition(s, [=[${Command.Equal[UseSlow]} && ${OnOff.Equal[off]}]=]) then
            r:assign(s, [=[UseSlow 0]=], false)
        end
        -- InstantRelease on Death
        if r:condition(s, [=[${Command.Equal[InstantRelease]} && ${OnOff.Equal[on]} ]=]) then
            r:assign(s, [=[InstantRelease 1]=], false)
        elseif r:condition(s, [=[${Command.Equal[InstantRelease]} && ${OnOff.Equal[off]}]=]) then
            r:assign(s, [=[InstantRelease 0]=], false)
        end
        -- Use Fellowship to port back on death
        if r:condition(s, [=[${Command.Equal[UseFellowship]} && ${OnOff.Equal[on]} ]=]) then
            r:assign(s, [=[UseFellowship 1]=], false)
        elseif r:condition(s, [=[${Command.Equal[UseFellowship]} && ${OnOff.Equal[off]}]=]) then
            r:assign(s, [=[UseFellowship 0]=], false)
        end
        r:command(s, [=[/echo >> Set ${Command}: ${OnOff}]=])
    end
    do return nil end
    -- -----------------------------------------------------------------------------
    -- SUB: Back Off and stop melee  New Version
    -- ----------------------------------------------------------------------------
end

function M.bind_backoff(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/echo Resetting. No Longer Backing off.]=])
    if r:condition(s, [=[${Target.ID}]=]) then
        r:command(s, [=[/target clear]=])
    end
    if r:condition(s, [=[${Me.Combat}]=]) then
        r:command(s, [=[/squelch /attack off]=])
    end
    if r:condition(s, [=[${Stick.Active}]=]) then
        r:command(s, [=[/stick off]=])
    end
    r:invoke(s, [=[autocampcheck]=], [=[]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Event Camping - end macro
    -- ----------------------------------------------------------------------------
end

function M.event_camping(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Me.Casting.ID}]=]) then
        r:command(s, [=[/stopcast]=])
    end
    r:command(s, [=[/endmacro]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Campfire ${Window[FellowshipWnd].Child[FP_CampPage].Child[FP_CampsiteViewer].Text}
    -- ----------------------------------------------------------------------------
end

function M.bind_campfire(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[(${Me.Fellowship.Campfire} && (${Select[${Me.Fellowship.CampfireZone},${Zone.Name}]} || ${Me.Fellowship.CampfireZone.Name.Find[guild hall]})) || (${Me.InInstance}==FALSE)]=]) then
        do return nil end
    end
    r:declare(s, [=[FellowCount int local 0]=])
    r:declare(s, [=[i int local]=])
    r:declare(s, [=[j int local]=])
    for _i1 = r:number(s, [=[1]=]), r:number(s, [=[${SpawnCount[pc radius 50]}]=]) do
        r:set(s, [=[i]=], _i1)
        for _i2 = r:number(s, [=[1]=]), r:number(s, [=[${Me.Fellowship.Members}]=]) do
            r:set(s, [=[j]=], _i2)
            if r:condition(s, [=[${NearestSpawn[${i},PC radius 50].CleanName.Equal[${Me.Fellowship.Member[${j}]}]}]=]) then
                r:assign(s, [=[FellowCount ${FellowCount}+1]=], true)
            end
        end
    end
    if r:condition(s, [=[${FellowCount}>=3]=]) then
        r:command(s, [=[/windowstate FellowshipWnd open]=])
        r:delay(s, [=[10]=], [=[]=])
        r:command(s, [=[/nomodkey /notify FellowshipWnd FP_Subwindows tabselect 2]=])
        r:command(s, [=[/nomodkey /notify FellowshipWnd FP_DestroyCampsite leftmouseup]=])
        r:delay(s, [=[5s]=], [=[${Window[ConfirmationDialogBox].Open}]=])
        if r:condition(s, [=[${Window[ConfirmationDialogBox].Open}]=]) then
            r:command(s, [=[/nomodkey /notify ConfirmationDialogBox Yes_Button leftmouseup]=])
        end
        r:delay(s, [=[5s]=], [=[!${Me.Fellowship.Campfire}]=])
        r:delay(s, [=[1s]=], [=[]=])
        r:command(s, [=[/nomodkey /notify FellowshipWnd FP_RefreshList leftmouseup]=])
        r:delay(s, [=[1s]=], [=[]=])
        r:command(s, [=[/nomodkey /notify FellowshipWnd FP_CampsiteKitList listselect 1]=])
        r:delay(s, [=[1s]=], [=[]=])
        r:command(s, [=[/nomodkey /notify FellowshipWnd FP_CreateCampsite leftmouseup]=])
        r:delay(s, [=[5s]=], [=[${Me.Fellowship.Campfire}]=])
        r:command(s, [=[/windowstate FellowshipWnd close]=])
        if r:condition(s, [=[${Me.Fellowship.Campfire}]=]) then
            r:command(s, [=[/echo Campfire Dropped]=])
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Event Zoned
    -- ----------------------------------------------------------------------------
end

function M.event_zoned(r, ...)
    local s = r:frame({{[=[Message]=], [=[string]=]}}, ...)
    r:invoke(s, [=[zoning]=], [=[]=])
    do return nil end
end

function M.zoning(r, ...)
    local s = r:frame({}, ...)
    r:delay(s, [=[1m]=], [=[!${Me.Zoning}]=])
    -- The legacy default is a placeholder, not a character name.
    local follow=(r:get(s,'FollowToonName') or ''):lower()
    if follow~='' and follow~='null' and follow~='nullnullnullnullnull' then
        r:delay(s, [=[1m]=], [=[${Spawn[${FollowToonName}].ID}]=])
    end
    r:delay(s, [=[50]=], [=[]=])
    if r:condition(s, [=[${ReturnToCamp}!=0]=]) then
        r:assign(s, [=[ReturnToCamp 0]=], false)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Load Ini
    -- ----------------------------------------------------------------------------
end

function M.loadini(r, ...)
    local s = r:frame({{[=[sectionName]=], [=[string]=]}, {[=[varName]=], [=[string]=]}, {[=[varType]=], [=[string]=]}, {[=[varValue]=], [=[string]=]}}, ...)
    if r:condition(s, [=[!${Defined[${varName}]} && ${Defined[varType]}]=]) then
        r:declare(s, [=[${varName} ${varType} outer 0]=])
    end
    if r:condition(s, [=[${Ini[${IniFileName},${sectionName},${varName},__AUTO_UNSET__].Equal[__AUTO_UNSET__]}]=]) then
        if r:condition(s, [=[${varValue.Length}]=]) then
            r:command(s, [=[/ini "${IniFileName}" "${sectionName}" "${varName}" "${varValue}"]=])
            r:assign(s, [=[${varName} ${varValue}]=], false)
            r:command(s, [=[/echo set ${varName} ${varValue}]=])
        end
    else
        r:assign(s, [=[${varName} ${Ini[${IniFileName},${sectionName},${varName}]}]=], false)
        r:command(s, [=[/echo set ${varName} ${${varName}}]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Set Ini
    -- ----------------------------------------------------------------------------
end

function M.setini(r, ...)
    local s = r:frame({{[=[sectionName]=], [=[string]=]}, {[=[varName]=], [=[string]=]}, {[=[varType]=], [=[string]=]}, {[=[varValue]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${varValue.Length}]=]) then
        r:command(s, [=[/ini "${IniFileName}" "${sectionName}" "${varName}" "${varValue}"]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: FollowToon
    -- ----------------------------------------------------------------------------
end

function M.followtoon(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Spawn[pc ${FollowToonName}].ID}]=]) then
        if r:condition(s, [=[${Me.Dead}]=]) then
            do return nil end
        end
        if r:condition(s, [=[${Spawn[pc ${FollowToonName}].Distance}>20 && !${Spawn[pc ${FollowToonName}].Dead} && ${Spawn[pc ${FollowToonName}].Distance}<400]=]) then
            r:command(s, [=[/squelch /afollow spawn ${Spawn[pc ${FollowToonName}].ID}]=])
            r:delay(s, [=[2s]=], [=[${Spawn[pc ${FollowToonName}].Distance}<20]=])
            if r:condition(s, [=[${Spawn[pc ${FollowToonName}].Distance}<20]=]) then
                r:command(s, [=[/squelch /afollow off]=])
            end
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: AutoCampCheck
    -- ----------------------------------------------------------------------------
end

function M.autocampcheck(r, ...)
    Camp.returnTick(r)
    -- ----------------------------------------------------------------------------
    -- SUB: BagModRods
    -- ----------------------------------------------------------------------------
end

function M.bagmodrods(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[(${Cursor.ID})&&${CursorTimer}==0&&${ShitOnCursor.Equal[NULL]}&&(${Me.FreeInventory}>1)]=]) then
        r:assign(s, [=[ShitOnCursor ${Cursor}]=], false)
        r:assign(s, [=[CursorTimer 1m]=], false)
    elseif r:condition(s, [=[${Cursor.ID}&&${CursorTimer}==0&&${ShitOnCursor.NotEqual[NULL]}&&(${Me.FreeInventory}>1)]=]) then
        r:command(s, [=[/echo Something has been left on cursor for over a minute Bagging it]=])
        r:command(s, [=[/autoinventory]=])
        r:assign(s, [=[ShitOnCursor NULL]=], false)
    elseif r:condition(s, [=[${Cursor.ID}&&${ShitOnCursor.Find[Transvergence]}&&(${Me.FreeInventory}>1)]=]) then
        r:command(s, [=[/echo Bagging Mod Rod]=])
        r:command(s, [=[/autoinventory]=])
        r:assign(s, [=[ShitOnCursor NULL]=], false)
    elseif r:condition(s, [=[${Cursor.ID}&&${ShitOnCursor.Find[Modulation]}&&(${Me.FreeInventory}>1)]=]) then
        r:command(s, [=[/echo Bagging Mod Rod]=])
        r:command(s, [=[/autoinventory]=])
        r:assign(s, [=[ShitOnCursor NULL]=], false)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Local and group Actors notifications
    -- ----------------------------------------------------------------------------
end

function M.autonotify(r, ...)
    local s = r:frame({{[=[message]=], [=[string]=]}}, ...)
    Bus.notice(r,r:get(s,'message'))
    do return nil end
end

function M.event_gainsomething(r, ...)
    local s = r:frame({{[=[Line]=], [=[string]=]}, {[=[text]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${Line.Find[ABILITY POINT!]}]=]) then
        r:invoke(s, [=[autonotify]=], [=["${Me.Name} gained an AA, now has ${Me.AAPoints} unspent."]=])
    elseif r:condition(s, [=[${Line.Find[LEVEL]}]=]) then
        r:invoke(s, [=[autonotify]=], [=["${Me.Name} gained a level, now is Level ${Me.Level}."]=])
    end
    do return nil end
end

function M.event_taskupdate(r, ...)
    local s = r:frame({{[=[Line]=], [=[string]=]}, {[=[name]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${acverbose}]=]) then
        r:invoke(s, [=[autonotify]=], [=["Task updated...(${name})"]=])
    end
    do return nil end
end

function M.checkplugin(r, ...)
    local s = r:frame({{[=[pluginname]=], [=[string]=]}}, ...)
    if r:condition(s, [=[!${Plugin[${pluginname}].IsLoaded}]=]) then
        r:command(s, [=[/echo Loading required plugin ${pluginname} for this session.]=])
        r:command(s, [=[/plugin ${pluginname} load noauto]=])
        r:delay(s, [=[5s]=], [=[${Plugin[${pluginname}].IsLoaded}]=])
    end
    if r:condition(s, [=[!${Plugin[${pluginname}].IsLoaded}]=]) then
        r:command(s, [=[/echo Required plugin ${pluginname} failed to load. Ending macro.]=])
        r:command(s, [=[/endmacro]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Death Sub
    -- ----------------------------------------------------------------------------
end

function M.deathsub(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/echo You are sleeping with the fishes]=])
    if r:condition(s, [=[${ReturnToCamp}!=0]=]) then
        r:assign(s, [=[ReturnToCamp 0]=], false)
    end
    ::deathsubwait::
    if r:condition(s, [=[${Window[RespawnWnd].Open} && ${UseFellowship}==1 && ${InstantRelease}==1]=]) then
        r:command(s, [=[/nomodkey /notify RespawnWnd RW_OptionsList listselect 1]=])
        r:delay(s, [=[1s]=], [=[]=])
        r:command(s, [=[/nomodkey /notify RespawnWnd RW_SelectButton leftmouseup]=])
        r:delay(s, [=[5s]=], [=[${Me.Zoning}]=])
    end
    if r:condition(s, [=[${Me.Hovering}]=]) then
        r:delay(s, [=[5]=], [=[]=])
        goto deathsubwait
    end
    r:delay(s, [=[1m]=], [=[!${Me.Zoning}]=])
    if r:condition(s, [=[${UseFellowship}==1 && ${FindItem["Fellowship Registration Insignia"].Timer}==0]=]) then
        r:delay(s, [=[30s]=], [=[${Me.CombatState.Equal[ACTIVE]}]=])
        r:command(s, [=[/useitem "Fellowship Registration Insignia"]=])
        r:delay(s, [=[2s]=], [=[${FindItem["Fellowship Registration Insignia"].Timer}!=0]=])
    elseif r:condition(s, [=[${UseFellowship}==1 && ${FindItem["Fellowship Registration Insignia"].Timer}!=0]=]) then
        r:command(s, [=[/echo Bummer, Insignia on cooldown, you must really suck at this game...]=])
    else
        r:command(s, [=[/echo Waiting on someone that knows how to heal to rez me]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SitCheck
    -- ----------------------------------------------------------------------------
end

function M.sitcheck(r, ...)
    local s = r:frame({}, ...)
    -- ---SIT Check
    if r:condition(s, [=[(${Me.Moving} || ${Me.XTarget[1].ID} || ${MoveTo.Moving} || ${Me.CombatState.Equal[COMBAT]} || ${Stick.Status.Equal[ON]} || ${AdvPath.Following}) && (${enablesit}==1)]=]) then
        r:assign(s, [=[enablesit 0]=], false)
    end
    -- --Out of Combat MedTime - Sitting
    if r:condition(s, [=[${Me.Standing} && !${Me.Moving} && ${Stick.Status.Equal[OFF]} && !${Me.XTarget[1].ID} && !${MoveTo.Moving} && !${AdvPath.Following} && ${Me.CombatState.NotEqual[COMBAT]}&&${Me.CombatState.NotEqual[DEBUFFED]}&&${enablesit}==0&&(${Me.PctMana}<=80&&${Me.MaxMana}>1000 || ${Me.PctEndurance}<=80)]=]) then
        r:assign(s, [=[enablesit 1]=], false)
    elseif r:condition(s, [=[${sittimer}==0&&${enablesit}==0&&${Me.Sitting}&&(${Me.Moving} || ${Me.XTarget[1].ID} || ${MoveTo.Moving} || ${Me.CombatState.Equal[COMBAT]} || ${Stick.Status.Equal[ON]} || ${AdvPath.Following})]=]) then
        r:command(s, [=[/stand]=])
        r:assign(s, [=[sittimer 10s]=], false)
    elseif r:condition(s, [=[${sittimer}==0&&${enablesit}==1&&!${Me.Sitting}]=]) then
        r:command(s, [=[/sit]=])
        r:assign(s, [=[sittimer 10s]=], false)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DiscQueue
    -- ----------------------------------------------------------------------------
end

function M.discqueue(r, ...)
    local s = r:frame({{[=[nextdisc]=], [=[string]=]}}, ...)
    if r:condition(s, [=[!${Me.Standing}]=]) then
        r:command(s, [=[/stand]=])
    end
    r:delay(s, [=[10]=], [=[${Me.Standing}]=])
    if r:condition(s, [=[${Window[SpellBookWnd].Open}]=]) then
        r:command(s, [=[/book]=])
    end
    if r:condition(s, [=[${Me.ActiveDisc.ID}]=]) then
        r:command(s, [=[/stopdisc]=])
    end
    r:delay(s, [=[20]=], [=[!${Me.ActiveDisc.ID}]=])
    r:command(s, [=[/squelch /disc ${nextdisc}]=])
    r:delay(s, [=[20]=], [=[${Me.ActiveDisc.ID}]=])
    r:delay(s, [=[8]=], [=[!${Me.CombatAbilityReady[${nextdisc}]}]=])
    r:command(s, [=[/echo Casting ${nextdisc}]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DiscNow
    -- ----------------------------------------------------------------------------
end

function M.discnow(r, ...)
    local s = r:frame({{[=[nextdisc]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${Window[CastingWindow].Open}]=]) then
        do return nil end
    end
    if r:condition(s, [=[!${Me.Standing}]=]) then
        r:command(s, [=[/stand]=])
    end
    r:delay(s, [=[10]=], [=[${Me.Standing}]=])
    if r:condition(s, [=[${Window[SpellBookWnd].Open}]=]) then
        r:command(s, [=[/book]=])
    end
    r:command(s, [=[/squelch /disc ${nextdisc}]=])
    r:delay(s, [=[8]=], [=[!${Me.CombatAbilityReady[${nextdisc}]}]=])
    r:command(s, [=[/echo Casting ${nextdisc}]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: AANow
    -- ----------------------------------------------------------------------------
end

function M.aanow(r, ...)
    local s = r:frame({{[=[nextaa]=], [=[int]=]}, {[=[aatargetid]=], [=[int]=]}}, ...)
    if r:condition(s, [=[${Spawn[ID ${aatargetid}].FeetWet}!=${Me.FeetWet}]=]) then
        do return nil end
    end
    if r:condition(s, [=[!${Me.Standing}]=]) then
        r:command(s, [=[/stand]=])
    end
    r:delay(s, [=[10]=], [=[${Me.Standing}]=])
    if r:condition(s, [=[${Window[SpellBookWnd].Open}]=]) then
        r:command(s, [=[/book]=])
    end
    if r:condition(s, [=[${Window[CastingWindow].Open}]=]) then
        r:command(s, [=[/interrupt]=])
    end
    r:delay(s, [=[5]=], [=[!${Window[CastingWindow].Open}]=])
    if r:condition(s, [=[${Target.ID}!=${aatargetid}&&${Spawn[id ${aatargetid}].ID}]=]) then
        r:command(s, [=[/target id ${aatargetid}]=])
        r:delay(s, [=[10]=], [=[${Target.ID}==${aatargetid}]=])
    end
    r:command(s, [=[/squelch /alt act ${nextaa}]=])
    r:delay(s, [=[8]=], [=[!${Me.AltAbilityReady[${nextaa}]}]=])
    r:command(s, [=[/echo Casting ${Me.AltAbility[${nextaa}].Name}]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: AbilityNow
    -- ----------------------------------------------------------------------------
end

function M.abilitynow(r, ...)
    local s = r:frame({{[=[nextability]=], [=[string]=]}}, ...)
    r:command(s, [=[/squelch /doability ${nextability}]=])
    r:delay(s, [=[8]=], [=[!${Me.AbilityReady[${nextability}]}]=])
    r:command(s, [=[/echo Casting ${nextability}]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: ItemNow
    -- ----------------------------------------------------------------------------
end

function M.itemnow(r, ...)
    local s = r:frame({{[=[nextitem]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${Window[CastingWindow].Open}]=]) then
        do return nil end
    end
    if r:condition(s, [=[!${Me.Standing}]=]) then
        r:command(s, [=[/stand]=])
    end
    r:delay(s, [=[10]=], [=[${Me.Standing}]=])
    if r:condition(s, [=[${Window[SpellBookWnd].Open}]=]) then
        r:command(s, [=[/book]=])
    end
    if r:condition(s, [=[${Window[CastingWindow].Open}]=]) then
        r:command(s, [=[/interrupt]=])
    end
    r:delay(s, [=[5]=], [=[!${Window[CastingWindow].Open}]=])
    r:command(s, [=[/useitem "${nextitem}"]=])
    r:delay(s, [=[15]=], [=[!${Me.ItemReady[${nextitem}]}]=])
    -- --Checks if item is used and does it again if not
    if r:condition(s, [=[${Me.ItemReady[${nextitem}]}&&${FindItem[${nextitem}].ID}]=]) then
        r:command(s, [=[/useitem "${nextitem}"]=])
        r:delay(s, [=[15]=], [=[!${Me.ItemReady[${nextitem}]}]=])
    end
    r:command(s, [=[/echo Using Item ${nextitem}]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SpellQueue
    -- ----------------------------------------------------------------------------
end

function M.autocastmemorized(r, ...)
    local s = r:frame({{[=[spellName]=], [=[string]=]}}, ...)
    local spell=r:get(s,'spellName')
    -- HoTs and promised heals have lasting effects. Never apply this check
    -- to direct heals, cures, nukes or resurrection.
    if (spell==r:get({},'wardspell') or spell==r:get({},'promheal')) and Buffs.targetBlocked(spell) then
        return 'CAST_SKIPPED'
    end
    -- MQ2Cast reports request status separately from the completed cast.
    if r:condition(s, [=[!${Me.Gem[${spellName}]} || !${Me.SpellReady[${spellName}]}]=]) then
        do return r:expand(s, [=[CAST_NOTREADY]=]) end
    end
    if r:condition(s, [=[!${Cast.Status.Equal[I]}]=]) then
        do return r:expand(s, [=[CAST_DISTRACTED]=]) end
    end
    r:command(s, [=[/casting "${spellName}" gem${Me.Gem[${spellName}]}]=])
    if r:condition(s, [=[!${Cast.Return.Equal[CAST_SUCCESS]}]=]) then
        do return r:expand(s, [=[${Cast.Return}]=]) end
    end
    r:delay(s, [=[30s]=], [=[${Cast.Status.Equal[I]}]=])
    if r:condition(s, [=[!${Cast.Status.Equal[I]}]=]) then
        do return r:expand(s, [=[CAST_UNKNOWN]=]) end
    end
    do return r:expand(s, [=[${Cast.Result}]=]) end
end

-- Persistent buffs use the target's actual buff state, not the caster's.
-- Check before memorizing and again immediately before casting.
function M.buffqueue(r,spell,id)
    id=tonumber(id)
    if not id or id<=0 or not Buffs.canRetry(r,spell,id) then return 'CAST_SKIPPED' end
    if id~=r:number({},'${Me.ID}') then
        if r:number({},'${Target.ID}')~=id then
            r:command({},'/target id '..id)
            r:delay({},'10','${Target.ID}=='..id)
        end
        r:delay({},'10','${Target.BuffsPopulated}')
    end
    local needed,reason=Buffs.needed(spell,id)
    Buffs.logDecision(r,spell,id,reason)
    if not needed then return 'CAST_SKIPPED' end
    local result=r:call('spellqueue',spell,id,1)
    if result=='CAST_TAKEHOLD' then Buffs.takeHold(r,spell,id) end
    return result
end

function M.spellqueue(r, ...)
    local s = r:frame({{[=[nextspell]=], [=[string]=]}, {[=[nextid]=], [=[int]=]}}, ...)
    r:declare(s, [=[result string local CAST_UNKNOWN]=])
    if r:condition(s, [=[!${Me.Book[${nextspell}]}]=]) then
        do return r:expand(s, [=[CAST_UNKNOWN]=]) end
    end
    if r:condition(s, [=[${Me.CurrentMana}<${Spell[${nextspell}].Mana}]=]) then
        do return r:expand(s, [=[CAST_OUTOFMANA]=]) end
    end
    if r:condition(s, [=[!${Spawn[id ${nextid}].ID}]=]) then
        do return r:expand(s, [=[CAST_NOTARGET]=]) end
    end
    if r:condition(s, [=[${Me.Sitting}]=]) then
        r:command(s, [=[/stand]=])
    end
    if r:condition(s, [=[${Window[SpellBookWnd].Open}]=]) then
        r:command(s, [=[/book]=])
    end
    if r:condition(s, [=[!${Me.Gem[${nextspell}]}]=]) then
        r:delay(s, [=[1s]=], [=[!${Me.Casting.ID}]=])
        r:invoke(s, [=[memspells]=], [=["${nextspell}" ${spellmisc}]=])
        if r:condition(s, [=[!${Me.XTarget[1].ID}]=]) then
            r:delay(s, [=[5s]=], [=[${Me.GemTimer[${nextspell}]}==0]=])
            r:delay(s, [=[5s]=], [=[${Me.SpellReady[${nextspell}]}]=])
        end
    end
    if r:condition(s, [=[!${Me.SpellReady[${nextspell}]}]=]) then
        do return r:expand(s, [=[CAST_NOTREADY]=]) end
    end
    if r:condition(s, [=[${Target.ID}!=${nextid}]=]) then
        if r:condition(s, [=[${Me.Combat}]=]) then
            r:command(s, [=[/squelch /attack off]=])
        end
        r:command(s, [=[/target id ${nextid}]=])
        r:delay(s, [=[10]=], [=[${Target.ID}==${nextid}]=])
        if r:condition(s, [=[${Target.FeetWet}!=${Me.FeetWet}]=]) then
            do return r:expand(s, [=[CAST_NOTARGET]=]) end
        end
        if r:condition(s, [=[${Target.Hovering} || ${Target.Type.Equal[Corpse]}]=]) then
            do return r:expand(s, [=[CAST_NOTARGET]=]) end
        end
    end
    if r:condition(s, [=[${Target.ID}!=${nextid}]=]) then
        do return r:expand(s, [=[CAST_NOTARGET]=]) end
    end
    if select(3,...)==1 and not Buffs.needed(r:get(s,'nextspell'),r:get(s,'nextid')) then return 'CAST_SKIPPED' end
    r:invoke(s, [=[autocastmemorized]=], [=["${nextspell}"]=])
    r:assign(s, [=[result ${Macro.Return}]=], false)
    if r:condition(s, [=[${result.Equal[CAST_SUCCESS]}]=]) then
        if r:condition(s, [=[${acverbose}]=]) then
            r:invoke(s, [=[autonotify]=], [=["${nextspell} => ${Spawn[id ${nextid}].Name}"]=])
        else
            r:command(s, [=[/echo ${nextspell} => ${Spawn[id ${nextid}].Name}]=])
        end
    end
    do return r:expand(s, [=[${result}]=]) end
    -- ----------------------------------------------------------------------------
    -- SUB: AutoVersionCheck
    -- ----------------------------------------------------------------------------
end

function M.autoversioncheck(r, ...)
    local s = r:frame({{[=[autoversion]=], [=[int]=]}}, ...)
    if r:condition(s, [=[${autoversion}!=9]=]) then
        r:command(s, [=[/echo AUTOSUBS VERSION MISMATCH]=])
        r:command(s, [=[/echo Update the matching class macro and auto_subs.inc together. Ending macro.]=])
        r:command(s, [=[/endmacro]=])
    end
    r:command(s, [=[/echo AutoSubs compatibility version 9]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: FindTarget
    -- ----------------------------------------------------------------------------
end

function M.findtarget(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[xt int local 1]=])
    r:declare(s, [=[xtlow int local ${AutoAssistAt}]=])
    r:declare(s, [=[xtid int local 0]=])
    if r:condition(s, [=[!${Spawn[npc id ${autotargetid}].ID}&&${autotargetid}!=0]=]) then
        r:assign(s, [=[autotargetid 0]=], false)
    end
    -- --Query XTarget to find hp percents
    for _i4 = r:number(s, [=[1]=]), r:number(s, [=[${Me.XTarget}]=]) do
        r:set(s, [=[xt]=], _i4)
        if r:condition(s, [=[${Me.XTarget[${xt}].PctHPs}<=${xtlow}&&${Spawn[id ${Me.XTarget[${xt}].ID} npc].ID}]=]) then
            r:assign(s, [=[xtlow ${Me.XTarget[${xt}].PctHPs}]=], false)
            r:assign(s, [=[xtid ${Me.XTarget[${xt}].ID}]=], false)
        end
    end
    -- --Check target matches MA if not based off lowest hp in XTarget
    if r:condition(s, [=[${Target.ID}!=${Me.GroupAssistTarget.ID} && ${Group.MainAssist.ID}!=${Me.ID} && ${autotargetid}!=${Me.GroupAssistTarget.ID} && ${Spawn[id ${Me.GroupAssistTarget.ID} npc].ID}]=]) then
        r:assign(s, [=[autotargetid ${Me.GroupAssistTarget.ID}]=], false)
    elseif r:condition(s, [=[(!${Group.MainAssist.ID}||${Group.MainAssist.ID}==${Me.ID})&&${Me.XTarget[1].ID}&&${Spawn[NPC id ${xtid}].ID}]=]) then
        r:assign(s, [=[autotargetid ${xtid}]=], false)
    end
    -- --Target the new target
    if r:condition(s, [=[${Target.ID}!=${autotargetid} && ${Spawn[npc id ${autotargetid}].ID}]=]) then
        r:command(s, [=[/squelch /target id ${autotargetid}]=])
        r:delay(s, [=[10]=], [=[${Target.ID}==${autotargetid}]=])
    end
    -- --Determine Engage
    if r:condition(s, [=[!${Me.Combat}&&${Me.XTarget[1].ID}&&${UseMelee}==1&&${Spawn[npc id ${autotargetid}].PctHPs}<=${AutoAssistAt}&&${Spawn[npc id ${autotargetid}].PctHPs}>0&&${Target.ID}==${autotargetid}&& ${Spawn[id ${autotargetid} npc los radius ${AutoCampRadius}].ID}]=]) then
        r:command(s, [=[/squelch /attack on]=])
        r:delay(s, [=[10]=], [=[${Me.Combat}]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Engage Target
    -- ----------------------------------------------------------------------------
end

function M.engagetarget(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Me.State.Equal[FEIGN]}]=]) then
        r:command(s, [=[/stand]=])
    end
    if r:condition(s, [=[${Me.Combat}&&${Me.XTarget[1].ID}&&${UseMelee}==1&&${Spawn[npc id ${autotargetid}].PctHPs}>0&&${Target.ID}==${autotargetid}&& ${Stick.Status.Equal[OFF]}]=]) then
        if r:condition(s, [=[${Math.Calc[${Target.MaxRangeTo}*0.8]} > 29]=]) then
            r:command(s, [=[/stick 25 moveback loose uw]=])
        else
            r:command(s, [=[/stick ${Math.Calc[${Target.MaxRangeTo}*0.8]} moveback loose uw]=])
        end
        r:delay(s, [=[10]=], [=[${Stick.Active}]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: FindNumTargets
    -- ----------------------------------------------------------------------------
end

function M.findnumtargets(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[xt int local 1]=])
    if r:condition(s, [=[!${Defined[numoftargets]}]=]) then
        r:declare(s, [=[numoftargets int outer 0]=])
    end
    r:assign(s, [=[numoftargets 0]=], false)
    -- --Query XTarget to find npcs
    for _i5 = r:number(s, [=[1]=]), r:number(s, [=[${Me.XTarget}]=]) do
        r:set(s, [=[xt]=], _i5)
        if r:condition(s, [=[${Me.XTarget[${xt}].Type.Equal[NPC]}]=]) then
            r:assign(s, [=[numoftargets ${numoftargets}+1]=], true)
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: MemSpells
    -- ----------------------------------------------------------------------------
end

function M.memspells(r, ...)
    local s = r:frame({{[=[memspell]=], [=[string]=]}, {[=[memgem]=], [=[int]=]}}, ...)
    if r:condition(s, [=[${Me.Casting.ID}]=]) then
        r:command(s, [=[/stopcast]=])
    end
    r:delay(s, [=[2s]=], [=[!${Me.Casting.ID}]=])
    if r:condition(s, [=[${memgem}<1 || ${memgem}>${Me.NumGems}]=]) then
        r:command(s, [=[/echo Invalid spell gem ${memgem}; ${Me.NumGems} gems available. Ending macro.]=])
        r:command(s, [=[/endmacro]=])
    end
    if r:condition(s, [=[!${Me.Book[${memspell}]}]=]) then
        do return nil end
    end
    r:command(s, [=[/echo Memorizing ${memspell}]=])
    r:command(s, [=[/memspell ${memgem} "${memspell}"]=])
    r:delay(s, [=[10s]=], [=[${Me.Gem[${memgem}].Name.Equal[${memspell}]}]=])
    if r:condition(s, [=[!${Me.Gem[${memgem}].Name.Equal[${memspell}]}]=]) then
        r:command(s, [=[/echo Memorization not confirmed for ${memspell}.]=])
    end
    do return nil end
end

return M
