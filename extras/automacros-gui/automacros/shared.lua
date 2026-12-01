local Bus=require('automacros.transport')
-- Generated from auto_subs.inc; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local tlo = require('automacros.tlo')
local TLO, num, on, str, text, eqi, findi = tlo.TLO, tlo.num, tlo.on, tlo.str, tlo.text, tlo.eqi, tlo.findi
local Camp=require('automacros.camp')
local Travel=require('automacros.travel')
local Quests=require('automacros.quests')
local Buffs=require('automacros.buffs')
local M = {}
M.events = {}
M.binds = {}
M.chat = {}

M.events[#M.events+1] = {'camping', '#*#seconds to prepare your camp.'}
M.events[#M.events+1] = {'gainsomething', '#*#You have gained|#1#|'}
M.events[#M.events+1] = {'taskupdate', '#*#Your task |#1#| has been updated#*#'}
M.events[#M.events+1] = {'zoned', 'LOADING, PLEASE WAIT#*#'}
M.events[#M.events+1] = {'zoned', 'You have entered#*#'}
M.binds['backoff'] = 'bind_backoff'
M.binds['campfire'] = 'bind_campfire'
M.binds['changevarint'] = 'bind_changevarint'
M.binds['togglevariable'] = 'bind_togglevariable'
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
    r:command(s, '/squelch /alias /camphere       /togglevariable ReturnToCamp')
    r:command(s, '/noparse /alias /campoff\t    /togglevariable ReturnToCamp 0')
    r:command(s, '/squelch /alias /campradius     /changevarint General CampRadius')
    r:command(s, '/squelch /alias /chase          /togglevariable ChaseAssist')
    r:command(s, '/squelch /alias /chaseoff       /changevarint General ChaseAssist 0')
    r:command(s, '/squelch /alias /chaseon        /changevarint General ChaseAssist 1')
    r:command(s, '/squelch /alias /meleeon        /togglevariable UseMelee 1')
    r:command(s, '/squelch /alias /meleeoff       /togglevariable UseMelee 0')
    r:command(s, '/squelch /alias /mezon          /changevarint Mez MezOn')
    r:command(s, '/squelch /alias /mezoff         /changevarint Mez MezOn 0')
    r:command(s, '/squelch /alias /slowon         /togglevariable UseSlow 1')
    r:command(s, '/squelch /alias /slowoff        /togglevariable UseSlow 0')
    r:command(s, '/noparse /alias /acverbose /togglevariable acverbose')
    r:command(s, '/squelch /alias /returntocamp   /togglevariable ReturnToCamp')
    r:command(s, '/noparse /alias /instantrelease /togglevariable InstantRelease')
    r:command(s, '/noparse /alias /usefellowship \t/togglevariable UseFellowship')
    do return nil end
end

function M.varsetup(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'autotargetid', 'int', 'outer', '0')
    r:define(s, 'sittimer', 'timer', 'outer', '0')
    r:define(s, 'enablesit', 'int', 'outer', '0')
    r:define(s, 'ReturnToCamp', 'int', 'outer', '0')
    r:define(s, 'AutoCampRadius', 'int', 'outer', '30')
    r:define(s, 'AutoCampX', 'float', 'outer', str(TLO.Me.X()))
    r:define(s, 'AutoCampY', 'float', 'outer', str(TLO.Me.Y()))
    r:define(s, 'AutoCampZ', 'float', 'outer', str(TLO.Me.Z()))
    r:define(s, 'AutoCampZone', 'int', 'outer', str(TLO.Zone.ID()))
    r:define(s, 'changetoini', 'int', 'outer', '0')
    r:define(s, 'targetcleartimer', 'timer', 'outer', '0')
    r:define(s, 'numoftargets', 'int', 'outer', '0')
    r:define(s, 'ChaseAssist', 'int', 'outer', '0')
    r:define(s, 'IniFileName', 'string', 'outer', 'automacros/Auto_Player_'..str(TLO.Me.CleanName())..'.ini')
    r:define(s, 'spellmisc', 'int', 'outer', str(TLO.Me.NumGems()))
    r:define(s, 'spellslots', 'int', 'outer', tostring(num(r:read(s, 'spellmisc'))-1))
    r:call('loadini', 'General', 'acverbose', 'int', '0')
    r:command(s, '/echo -----Auto '..str(TLO.Me.Class())..' LOADING------')
    if on(TLO.Me.XTarget(1).TargetType.NotEqual('Auto Hater')()) then
        r:command(s, '/echo Extended Target 1 HAS TO BE SET TO Auto Hater')
        r:command(s, '/xtarget set 1 Autohater')
        r:command(s, '/echo Set Extended Target 1 to Auto')
    end
    -- -Check for loaded plugins
    r:call('checkplugin', 'MQ2Cast')
    r:call('checkplugin', 'MQ2Exchange')
    r:call('checkplugin', 'MQ2Rez')
    r:call('checkplugin', 'MQ2AdvPath')
    r:call('checkplugin', 'MQ2MoveUtils')
    -- Enable acceptance without changing the character's minimum rez
    -- percentage or release-to-bind policy.
    if on(TLO.Plugin('MQ2Rez').IsLoaded()) and not on(TLO.Rez.Accept()) then
        r:command(s, '/rez accept on')
    end
    if on(TLO.Me.Class.ShortName.Equal('BRD')()) and on(TLO.Plugin('MQ2Twist').IsLoaded()) then
        r:command(s, '/echo Auto-BRD controls its own songs. Stop/unload MQ2Twist before starting this macro.')
        r:command(s, '/endmacro')
    end
    do return nil end
    -- ------------------------KissAssist Alias 9.2.4 Updates-----------------------
    -- ----------------------------------------------------------------------------
    -- SUB: Bind Change Var Int resets various interger settings from ini file
    -- ----------------------------------------------------------------------------
end

function M.bind_changevarint(r, ...)
    local s = r:frame({{'ISection', 'string'}, {'IName', 'string'}, {'IVar', 'int'}}, ...)
    r:set(s, 'changetoini', '1')
    -- ChaseAssist Var Set
    if eqi(text(r:read(s, 'iname')), 'ChaseAssist') and num(r:read(s, 'ivar'))==1 and on(TLO.Target.Type.Equal('PC')()) then
        r:set(s, 'FollowToonName', str(TLO.Target.Name()))
        r:command(s, '/echo Following '..str(TLO.If((eqi(text(r:read(s, 'followtoonname')), 'NULL ') and 'TRUE' or 'FALSE')..',OFF,'..text(r:read(s, 'followtoonname')))()))
    elseif eqi(text(r:read(s, 'iname')), 'ChaseAssist') and num(r:read(s, 'ivar'))==0 then
        r:set(s, 'FollowToonName', 'NULL')
        r:command(s, '/echo Following OFF')
        if on(TLO.AdvPath.Following()) then
            r:command(s, '/docommand /afollow off')
        end
    end
    -- Camp Radius Set
    if eqi(text(r:read(s, 'iname')), 'CampRadius') and num(r:read(s, 'ivar'))>=20 and num(r:read(s, 'ivar'))<=100 then
        r:set(s, 'AutoCampRadius', text(r:read(s, 'ivar')))
        r:command(s, '/echo Camp Radius set to '..text(r:read(s, 'ivar')))
    elseif eqi(text(r:read(s, 'iname')), 'CampRadius') and (num(r:read(s, 'ivar'))<20 or num(r:read(s, 'ivar'))>100) then
        r:command(s, '/echo Invalid Camp Radius - Set between 20-100 units')
    end
    -- Mez Var Change
    if eqi(text(r:read(s, 'iname')), 'MezOn') and num(r:read(s, 'ivar'))~=0 then
        r:set(s, 'UseMez', '1')
        r:command(s, '/echo Mez is now On')
    elseif eqi(text(r:read(s, 'iname')), 'MezOn') and num(r:read(s, 'ivar'))~=1 then
        r:set(s, 'UseMez', '0')
        r:command(s, '/echo Mez is now Off')
    end
    do return nil end
    -- -------------------------------------------------------------------------------------
    -- SUB: Bind_ToggleVariable  Check whenever the player is changing any variable via /echo
    -- -------------------------------------------------------------------------------------
end

function M.bind_togglevariable(r, ...)
    local s = r:frame({{'Command', 'string'}, {'Command2', 'string'}, {'Command3', 'string'}}, ...)
    r:define(s, 'i', 'int', 'local')
    r:define(s, 'OnOff', 'string', 'local', 'NULL')
    -- Toggle Variables & Set Variables
    if r:entry(s, text(r:read(s, 'command')))~=nil then
        if #text(r:read(s, 'command2'))~=0 and not eqi(text(r:read(s, 'command2')), 'null') then
            if on(TLO.Select(text(r:read(s, 'command2'))..',0,off')()) then
                r:set(s, text(r:read(s, 'command')), '0')
                r:set(s, 'OnOff', 'Off')
            elseif on(TLO.Select(text(r:read(s, 'command2'))..',1,on')()) then
                r:set(s, text(r:read(s, 'command')), '1')
                r:set(s, 'OnOff', 'On')
            end
        elseif on(r:get(s, text(r:read(s, 'command')))) then
            r:set(s, text(r:read(s, 'command')), '0')
            r:set(s, 'OnOff', 'Off')
        else
            r:set(s, text(r:read(s, 'command')), '1')
            r:set(s, 'OnOff', 'On')
        end
        r:set(s, 'changetoini', '1')
        -- Camp Toggle
        if eqi(text(r:read(s, 'command')), 'ReturnToCamp') and eqi(text(r:read(s, 'onoff')), 'on') then
            r:command(s, '/echo Camp turned ON')
            r:set(s, 'ReturnToCamp', '1')
            Camp.capture(r)
        elseif eqi(text(r:read(s, 'command')), 'ReturnToCamp') and eqi(text(r:read(s, 'onoff')), 'off') then
            r:command(s, '/echo Turning ALL Camp settings to OFF')
            r:set(s, 'ReturnToCamp', '0')
            r.pendingCamp=nil;r.campReturnPaused=nil;Camp.stop(r)
        end
        -- Chase Toon Toggle
        if eqi(text(r:read(s, 'command')), 'ChaseAssist') and eqi(text(r:read(s, 'onoff')), 'on') and on(TLO.Target.Type.Equal('PC')()) then
            r:set(s, 'FollowToonName', str(TLO.Target.Name()))
            r:command(s, '/echo Following '..str(TLO.If((eqi(text(r:read(s, 'followtoonname')), 'NULL ') and 'TRUE' or 'FALSE')..',OFF,'..text(r:read(s, 'followtoonname')))()))
        elseif eqi(text(r:read(s, 'command')), 'ChaseAssist') and eqi(text(r:read(s, 'onoff')), 'off') then
            r:set(s, 'FollowToonName', 'NULL')
            r:command(s, '/echo Following OFF')
            if on(TLO.AdvPath.Following()) then
                r:command(s, '/docommand /afollow off')
            end
        end
        -- Melee Toggle
        if eqi(text(r:read(s, 'command')), 'UseMelee') and eqi(text(r:read(s, 'onoff')), 'on') then
            r:set(s, 'UseMelee', '1')
        elseif eqi(text(r:read(s, 'command')), 'UseMelee') and eqi(text(r:read(s, 'onoff')), 'off') then
            r:set(s, 'UseMelee', '0')
            if on(TLO.Me.Combat()) then
                r:command(s, '/attack off')
            end
            if on(TLO.Stick.Active()) then
                r:command(s, '/stick off')
            end
        end
        -- Slow Toggle
        if eqi(text(r:read(s, 'command')), 'UseSlow') and eqi(text(r:read(s, 'onoff')), 'on') then
            r:set(s, 'UseSlow', '1')
        elseif eqi(text(r:read(s, 'command')), 'UseSlow') and eqi(text(r:read(s, 'onoff')), 'off') then
            r:set(s, 'UseSlow', '0')
        end
        -- InstantRelease on Death
        if eqi(text(r:read(s, 'command')), 'InstantRelease') and eqi(text(r:read(s, 'onoff')), 'on') then
            r:set(s, 'InstantRelease', '1')
        elseif eqi(text(r:read(s, 'command')), 'InstantRelease') and eqi(text(r:read(s, 'onoff')), 'off') then
            r:set(s, 'InstantRelease', '0')
        end
        -- Use Fellowship to port back on death
        if eqi(text(r:read(s, 'command')), 'UseFellowship') and eqi(text(r:read(s, 'onoff')), 'on') then
            r:set(s, 'UseFellowship', '1')
        elseif eqi(text(r:read(s, 'command')), 'UseFellowship') and eqi(text(r:read(s, 'onoff')), 'off') then
            r:set(s, 'UseFellowship', '0')
        end
        r:command(s, '/echo >> Set '..text(r:read(s, 'command'))..': '..text(r:read(s, 'onoff')))
    end
    do return nil end
    -- -----------------------------------------------------------------------------
    -- SUB: Back Off and stop melee  New Version
    -- ----------------------------------------------------------------------------
end

function M.bind_backoff(r, ...)
    local s = r:frame({}, ...)
    r:command(s, '/echo Resetting. No Longer Backing off.')
    if on(TLO.Target.ID()) then
        r:command(s, '/target clear')
    end
    if on(TLO.Me.Combat()) then
        r:command(s, '/squelch /attack off')
    end
    if on(TLO.Stick.Active()) then
        r:command(s, '/stick off')
    end
    r:call('autocampcheck')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Event Camping - end macro
    -- ----------------------------------------------------------------------------
end

function M.event_camping(r, ...)
    local s = r:frame({}, ...)
    if on(TLO.Me.Casting.ID()) then
        r:command(s, '/stopcast')
    end
    r:command(s, '/endmacro')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Campfire ${Window[FellowshipWnd].Child[FP_CampPage].Child[FP_CampsiteViewer].Text}
    -- ----------------------------------------------------------------------------
end

function M.bind_campfire(r, ...)
    local s = r:frame({}, ...)
    if (on(TLO.Me.Fellowship.Campfire()) and (on(TLO.Select(str(TLO.Me.Fellowship.CampfireZone())..','..str(TLO.Zone.Name()))()) or on(TLO.Me.Fellowship.CampfireZone.Name.Find('guild hall')()))) or (num(TLO.Me.InInstance())==0) then
        do return nil end
    end
    r:define(s, 'FellowCount', 'int', 'local', '0')
    r:define(s, 'i', 'int', 'local')
    r:define(s, 'j', 'int', 'local')
    for _i1 = 1, num(TLO.SpawnCount('pc radius 50')()) do
        r:set(s, 'i', _i1)
        for _i2 = 1, num(TLO.Me.Fellowship.Members()) do
            r:set(s, 'j', _i2)
            if on(TLO.NearestSpawn(text(r:read(s, 'i'))..',PC radius 50').CleanName.Equal(str(TLO.Me.Fellowship.Member(text(r:read(s, 'j')))()))()) then
                r:set(s, 'FellowCount', num(r:read(s, 'fellowcount'))+1)
            end
        end
    end
    if num(r:read(s, 'fellowcount'))>=3 then
        r:command(s, '/windowstate FellowshipWnd open')
        r:wait(1000)
        r:command(s, '/nomodkey /notify FellowshipWnd FP_Subwindows tabselect 2')
        r:command(s, '/nomodkey /notify FellowshipWnd FP_DestroyCampsite leftmouseup')
        r:wait(5000, function() return on(TLO.Window('ConfirmationDialogBox').Open()) end)
        if on(TLO.Window('ConfirmationDialogBox').Open()) then
            r:command(s, '/nomodkey /notify ConfirmationDialogBox Yes_Button leftmouseup')
        end
        r:wait(5000, function() return not on(TLO.Me.Fellowship.Campfire()) end)
        r:wait(1000)
        r:command(s, '/nomodkey /notify FellowshipWnd FP_RefreshList leftmouseup')
        r:wait(1000)
        r:command(s, '/nomodkey /notify FellowshipWnd FP_CampsiteKitList listselect 1')
        r:wait(1000)
        r:command(s, '/nomodkey /notify FellowshipWnd FP_CreateCampsite leftmouseup')
        r:wait(5000, function() return on(TLO.Me.Fellowship.Campfire()) end)
        r:command(s, '/windowstate FellowshipWnd close')
        if on(TLO.Me.Fellowship.Campfire()) then
            r:command(s, '/echo Campfire Dropped')
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Event Zoned
    -- ----------------------------------------------------------------------------
end

function M.event_zoned(r, ...)
    local s = r:frame({{'Message', 'string'}}, ...)
    r:call('zoning')
    do return nil end
end

function M.zoning(r, ...)
    local s = r:frame({}, ...)
    r:wait(60000, function() return not on(TLO.Me.Zoning()) end)
    -- The legacy default is a placeholder, not a character name.
    local follow=(r:get(s,'FollowToonName') or ''):lower()
    if follow~='' and follow~='null' and follow~='nullnullnullnullnull' then
        r:wait(60000, function() return on(TLO.Spawn(text(r:read(s, 'followtoonname'))).ID()) end)
    end
    r:wait(5000)
    if num(r:read(s, 'returntocamp'))~=0 then
        r:set(s, 'ReturnToCamp', '0')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Load Ini
    -- ----------------------------------------------------------------------------
end

function M.loadini(r, ...)
    local s = r:frame({{'sectionName', 'string'}, {'varName', 'string'}, {'varType', 'string'}, {'varValue', 'string'}}, ...)
    if not (r:entry(s, text(r:read(s, 'varname')))~=nil) and r:entry(s, 'varType')~=nil then
        r:define(s, text(r:read(s, 'varname')), text(r:read(s, 'vartype')), 'outer', '0')
    end
    if on(TLO.Ini(text(r:read(s, 'inifilename'))..','..text(r:read(s, 'sectionname'))..','..text(r:read(s, 'varname'))..',__AUTO_UNSET__').Equal('__AUTO_UNSET__')()) then
        if #text(r:read(s, 'varvalue'))~=0 then
            r:command(s, '/ini "'..text(r:read(s, 'inifilename'))..'" "'..text(r:read(s, 'sectionname'))..'" "'..text(r:read(s, 'varname'))..'" "'..text(r:read(s, 'varvalue'))..'"')
            r:set(s, text(r:read(s, 'varname')), text(r:read(s, 'varvalue')))
            r:command(s, '/echo set '..text(r:read(s, 'varname'))..' '..text(r:read(s, 'varvalue')))
        end
    else
        r:set(s, text(r:read(s, 'varname')), str(TLO.Ini(text(r:read(s, 'inifilename'))..','..text(r:read(s, 'sectionname'))..','..text(r:read(s, 'varname')))()))
        r:command(s, '/echo set '..text(r:read(s, 'varname'))..' '..text(r:get(s, text(r:read(s, 'varname')))))
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Set Ini
    -- ----------------------------------------------------------------------------
end

function M.setini(r, ...)
    local s = r:frame({{'sectionName', 'string'}, {'varName', 'string'}, {'varType', 'string'}, {'varValue', 'string'}}, ...)
    if #text(r:read(s, 'varvalue'))~=0 then
        r:command(s, '/ini "'..text(r:read(s, 'inifilename'))..'" "'..text(r:read(s, 'sectionname'))..'" "'..text(r:read(s, 'varname'))..'" "'..text(r:read(s, 'varvalue'))..'"')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: FollowToon
    -- ----------------------------------------------------------------------------
end

function M.followtoon(r, ...)
    local s = r:frame({}, ...)
    if on(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).ID()) then
        if on(TLO.Me.Dead()) then
            do return nil end
        end
        if num(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).Distance())>20 and not on(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).Dead()) and num(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).Distance())<400 then
            r:command(s, '/squelch /afollow spawn '..str(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).ID()))
            r:wait(2000, function() return num(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).Distance())<20 end)
            if num(TLO.Spawn('pc '..text(r:read(s, 'followtoonname'))).Distance())<20 then
                r:command(s, '/squelch /afollow off')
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
    if on(TLO.Cursor.ID()) and num(r:read(s, 'cursortimer'))==0 and eqi(text(r:read(s, 'shitoncursor')), 'NULL') and (num(TLO.Me.FreeInventory())>1) then
        r:set(s, 'ShitOnCursor', str(TLO.Cursor()))
        r:set(s, 'CursorTimer', '1m')
    elseif on(TLO.Cursor.ID()) and num(r:read(s, 'cursortimer'))==0 and not eqi(text(r:read(s, 'shitoncursor')), 'NULL') and (num(TLO.Me.FreeInventory())>1) then
        r:command(s, '/echo Something has been left on cursor for over a minute Bagging it')
        r:command(s, '/autoinventory')
        r:set(s, 'ShitOnCursor', 'NULL')
    elseif on(TLO.Cursor.ID()) and findi(text(r:read(s, 'shitoncursor')), 'Transvergence')~=0 and (num(TLO.Me.FreeInventory())>1) then
        r:command(s, '/echo Bagging Mod Rod')
        r:command(s, '/autoinventory')
        r:set(s, 'ShitOnCursor', 'NULL')
    elseif on(TLO.Cursor.ID()) and findi(text(r:read(s, 'shitoncursor')), 'Modulation')~=0 and (num(TLO.Me.FreeInventory())>1) then
        r:command(s, '/echo Bagging Mod Rod')
        r:command(s, '/autoinventory')
        r:set(s, 'ShitOnCursor', 'NULL')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Local and group Actors notifications
    -- ----------------------------------------------------------------------------
end

function M.autonotify(r, ...)
    local s = r:frame({{'message', 'string'}}, ...)
    Bus.notice(r,r:get(s,'message'))
    do return nil end
end

function M.event_gainsomething(r, ...)
    local s = r:frame({{'Line', 'string'}, {'text', 'string'}}, ...)
    if findi(text(r:read(s, 'line')), 'ABILITY POINT!')~=0 then
        r:call('autonotify', str(TLO.Me.Name())..' gained an AA, now has '..str(TLO.Me.AAPoints())..' unspent.')
    elseif findi(text(r:read(s, 'line')), 'LEVEL')~=0 then
        r:call('autonotify', str(TLO.Me.Name())..' gained a level, now is Level '..str(TLO.Me.Level())..'.')
    end
    do return nil end
end

function M.event_taskupdate(r, ...)
    local s = r:frame({{'Line', 'string'}, {'name', 'string'}}, ...)
    if on(r:read(s, 'acverbose')) then
        r:call('autonotify', 'Task updated...('..text(r:read(s, 'name'))..')')
    end
    do return nil end
end

function M.checkplugin(r, ...)
    local s = r:frame({{'pluginname', 'string'}}, ...)
    if not on(TLO.Plugin(text(r:read(s, 'pluginname'))).IsLoaded()) then
        r:command(s, '/echo Loading required plugin '..text(r:read(s, 'pluginname'))..' for this session.')
        r:command(s, '/plugin '..text(r:read(s, 'pluginname'))..' load noauto')
        r:wait(5000, function() return on(TLO.Plugin(text(r:read(s, 'pluginname'))).IsLoaded()) end)
    end
    if not on(TLO.Plugin(text(r:read(s, 'pluginname'))).IsLoaded()) then
        r:command(s, '/echo Required plugin '..text(r:read(s, 'pluginname'))..' failed to load. Ending macro.')
        r:command(s, '/endmacro')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Death Sub
    -- ----------------------------------------------------------------------------
end

function M.deathsub(r, ...)
    local s = r:frame({}, ...)
    r:command(s, '/echo You are sleeping with the fishes')
    if num(r:read(s, 'returntocamp'))~=0 then
        r:set(s, 'ReturnToCamp', '0')
    end
    ::deathsubwait::
    if on(TLO.Window('RespawnWnd').Open()) and num(r:read(s, 'usefellowship'))==1 and num(r:read(s, 'instantrelease'))==1 then
        r:command(s, '/nomodkey /notify RespawnWnd RW_OptionsList listselect 1')
        r:wait(1000)
        r:command(s, '/nomodkey /notify RespawnWnd RW_SelectButton leftmouseup')
        r:wait(5000, function() return on(TLO.Me.Zoning()) end)
    end
    if on(TLO.Me.Hovering()) then
        r:wait(500)
        goto deathsubwait
    end
    r:wait(60000, function() return not on(TLO.Me.Zoning()) end)
    if num(r:read(s, 'usefellowship'))==1 and num(TLO.FindItem('"Fellowship Registration Insignia"').Timer())==0 then
        r:wait(30000, function() return on(TLO.Me.CombatState.Equal('ACTIVE')()) end)
        r:command(s, '/useitem "Fellowship Registration Insignia"')
        r:wait(2000, function() return num(TLO.FindItem('"Fellowship Registration Insignia"').Timer())~=0 end)
    elseif num(r:read(s, 'usefellowship'))==1 and num(TLO.FindItem('"Fellowship Registration Insignia"').Timer())~=0 then
        r:command(s, '/echo Bummer, Insignia on cooldown, you must really suck at this game...')
    else
        r:command(s, '/echo Waiting on someone that knows how to heal to rez me')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SitCheck
    -- ----------------------------------------------------------------------------
end

function M.sitcheck(r, ...)
    local s = r:frame({}, ...)
    -- ---SIT Check
    if (on(TLO.Me.Moving()) or on(TLO.Me.XTarget(1).ID()) or on(TLO.MoveTo.Moving()) or on(TLO.Me.CombatState.Equal('COMBAT')()) or on(TLO.Stick.Status.Equal('ON')()) or on(TLO.AdvPath.Following())) and (num(r:read(s, 'enablesit'))==1) then
        r:set(s, 'enablesit', '0')
    end
    -- --Out of Combat MedTime - Sitting
    if on(TLO.Me.Standing()) and not on(TLO.Me.Moving()) and on(TLO.Stick.Status.Equal('OFF')()) and not on(TLO.Me.XTarget(1).ID()) and not on(TLO.MoveTo.Moving()) and not on(TLO.AdvPath.Following()) and on(TLO.Me.CombatState.NotEqual('COMBAT')()) and on(TLO.Me.CombatState.NotEqual('DEBUFFED')()) and num(r:read(s, 'enablesit'))==0 and (num(TLO.Me.PctMana())<=80 and num(TLO.Me.MaxMana())>1000 or num(TLO.Me.PctEndurance())<=80) then
        r:set(s, 'enablesit', '1')
    elseif num(r:read(s, 'sittimer'))==0 and num(r:read(s, 'enablesit'))==0 and on(TLO.Me.Sitting()) and (on(TLO.Me.Moving()) or on(TLO.Me.XTarget(1).ID()) or on(TLO.MoveTo.Moving()) or on(TLO.Me.CombatState.Equal('COMBAT')()) or on(TLO.Stick.Status.Equal('ON')()) or on(TLO.AdvPath.Following())) then
        r:command(s, '/stand')
        r:set(s, 'sittimer', '10s')
    elseif num(r:read(s, 'sittimer'))==0 and num(r:read(s, 'enablesit'))==1 and not on(TLO.Me.Sitting()) then
        r:command(s, '/sit')
        r:set(s, 'sittimer', '10s')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DiscQueue
    -- ----------------------------------------------------------------------------
end

function M.discqueue(r, ...)
    local s = r:frame({{'nextdisc', 'string'}}, ...)
    if not on(TLO.Me.Standing()) then
        r:command(s, '/stand')
    end
    r:wait(1000, function() return on(TLO.Me.Standing()) end)
    if on(TLO.Window('SpellBookWnd').Open()) then
        r:command(s, '/book')
    end
    if on(TLO.Me.ActiveDisc.ID()) then
        r:command(s, '/stopdisc')
    end
    r:wait(2000, function() return not on(TLO.Me.ActiveDisc.ID()) end)
    r:command(s, '/squelch /disc '..text(r:read(s, 'nextdisc')))
    r:wait(2000, function() return on(TLO.Me.ActiveDisc.ID()) end)
    r:wait(800, function() return not on(r:abilityReady(text(r:read(s, 'nextdisc')))) end)
    r:command(s, '/echo Casting '..text(r:read(s, 'nextdisc')))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DiscNow
    -- ----------------------------------------------------------------------------
end

function M.discnow(r, ...)
    local s = r:frame({{'nextdisc', 'string'}}, ...)
    if on(TLO.Window('CastingWindow').Open()) then
        do return nil end
    end
    if not on(TLO.Me.Standing()) then
        r:command(s, '/stand')
    end
    r:wait(1000, function() return on(TLO.Me.Standing()) end)
    if on(TLO.Window('SpellBookWnd').Open()) then
        r:command(s, '/book')
    end
    r:command(s, '/squelch /disc '..text(r:read(s, 'nextdisc')))
    r:wait(800, function() return not on(r:abilityReady(text(r:read(s, 'nextdisc')))) end)
    r:command(s, '/echo Casting '..text(r:read(s, 'nextdisc')))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: AANow
    -- ----------------------------------------------------------------------------
end

function M.aanow(r, ...)
    local s = r:frame({{'nextaa', 'int'}, {'aatargetid', 'int'}}, ...)
    if num(TLO.Spawn('ID '..text(r:read(s, 'aatargetid'))).FeetWet())~=num(TLO.Me.FeetWet()) then
        do return nil end
    end
    if not on(TLO.Me.Standing()) then
        r:command(s, '/stand')
    end
    r:wait(1000, function() return on(TLO.Me.Standing()) end)
    if on(TLO.Window('SpellBookWnd').Open()) then
        r:command(s, '/book')
    end
    if on(TLO.Window('CastingWindow').Open()) then
        r:command(s, '/interrupt')
    end
    r:wait(500, function() return not on(TLO.Window('CastingWindow').Open()) end)
    if num(TLO.Target.ID())~=num(r:read(s, 'aatargetid')) and on(TLO.Spawn('id '..text(r:read(s, 'aatargetid'))).ID()) then
        r:command(s, '/target id '..text(r:read(s, 'aatargetid')))
        r:wait(1000, function() return num(TLO.Target.ID())==num(r:read(s, 'aatargetid')) end)
    end
    r:command(s, '/squelch /alt act '..text(r:read(s, 'nextaa')))
    r:wait(800, function() return not on(TLO.Me.AltAbilityReady(text(r:read(s, 'nextaa')))()) end)
    r:command(s, '/echo Casting '..str(TLO.Me.AltAbility(text(r:read(s, 'nextaa'))).Name()))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: AbilityNow
    -- ----------------------------------------------------------------------------
end

function M.abilitynow(r, ...)
    local s = r:frame({{'nextability', 'string'}}, ...)
    r:command(s, '/squelch /doability '..text(r:read(s, 'nextability')))
    r:wait(800, function() return not on(TLO.Me.AbilityReady(text(r:read(s, 'nextability')))()) end)
    r:command(s, '/echo Casting '..text(r:read(s, 'nextability')))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: ItemNow
    -- ----------------------------------------------------------------------------
end

function M.itemnow(r, ...)
    local s = r:frame({{'nextitem', 'string'}}, ...)
    if on(TLO.Window('CastingWindow').Open()) then
        do return nil end
    end
    if not on(TLO.Me.Standing()) then
        r:command(s, '/stand')
    end
    r:wait(1000, function() return on(TLO.Me.Standing()) end)
    if on(TLO.Window('SpellBookWnd').Open()) then
        r:command(s, '/book')
    end
    if on(TLO.Window('CastingWindow').Open()) then
        r:command(s, '/interrupt')
    end
    r:wait(500, function() return not on(TLO.Window('CastingWindow').Open()) end)
    r:command(s, '/useitem "'..text(r:read(s, 'nextitem'))..'"')
    r:wait(1500, function() return not on(TLO.Me.ItemReady(text(r:read(s, 'nextitem')))()) end)
    -- --Checks if item is used and does it again if not
    if on(TLO.Me.ItemReady(text(r:read(s, 'nextitem')))()) and on(TLO.FindItem(text(r:read(s, 'nextitem'))).ID()) then
        r:command(s, '/useitem "'..text(r:read(s, 'nextitem'))..'"')
        r:wait(1500, function() return not on(TLO.Me.ItemReady(text(r:read(s, 'nextitem')))()) end)
    end
    r:command(s, '/echo Using Item '..text(r:read(s, 'nextitem')))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SpellQueue
    -- ----------------------------------------------------------------------------
end

function M.autocastmemorized(r, ...)
    local s = r:frame({{'spellName', 'string'}}, ...)
    local spell=r:get(s,'spellName')
    -- HoTs and promised heals have lasting effects. Never apply this check
    -- to direct heals, cures, nukes or resurrection.
    if (spell==r:get({},'wardspell') or spell==r:get({},'promheal')) and Buffs.targetBlocked(spell) then
        return 'CAST_SKIPPED'
    end
    -- MQ2Cast reports request status separately from the completed cast.
    if not on(TLO.Me.Gem(text(r:read(s, 'spellname')))()) or not on(TLO.Me.SpellReady(text(r:read(s, 'spellname')))()) then
        do return 'CAST_NOTREADY' end
    end
    if not on(TLO.Cast.Status.Equal('I')()) then
        do return 'CAST_DISTRACTED' end
    end
    r:command(s, '/casting "'..text(r:read(s, 'spellname'))..'" gem'..str(TLO.Me.Gem(text(r:read(s, 'spellname')))()))
    if not on(TLO.Cast.Return.Equal('CAST_SUCCESS')()) then
        do return str(TLO.Cast.Return()) end
    end
    r:waitCast(30000)
    if not on(TLO.Cast.Status.Equal('I')()) then
        do return 'CAST_UNKNOWN' end
    end
    do return str(TLO.Cast.Result()) end
end

-- Persistent buffs use the target's actual buff state, not the caster's.
-- Check before memorizing and again immediately before casting.
function M.buffqueue(r,spell,id)
    id=tonumber(id)
    if not id or id<=0 or not Buffs.canRetry(r,spell,id) then return 'CAST_SKIPPED' end
    if id~=num(TLO.Me.ID()) then
        if num(TLO.Target.ID())~=id then
            r:command({},'/target id '..id)
            r:wait(1000, function() return num(TLO.Target.ID())==id end)
        end
        r:wait(1000, function() return on(TLO.Target.BuffsPopulated()) end)
    end
    local needed,reason=Buffs.needed(spell,id)
    Buffs.logDecision(r,spell,id,reason)
    if not needed then return 'CAST_SKIPPED' end
    local result=r:call('spellqueue',spell,id,1)
    if result=='CAST_TAKEHOLD' then Buffs.takeHold(r,spell,id) end
    return result
end

function M.spellqueue(r, ...)
    local s = r:frame({{'nextspell', 'string'}, {'nextid', 'int'}}, ...)
    r:define(s, 'result', 'string', 'local', 'CAST_UNKNOWN')
    if not on(TLO.Me.Book(text(r:read(s, 'nextspell')))()) then
        do return 'CAST_UNKNOWN' end
    end
    if num(TLO.Me.CurrentMana())<num(TLO.Spell(text(r:read(s, 'nextspell'))).Mana()) then
        do return 'CAST_OUTOFMANA' end
    end
    if not on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).ID()) then
        do return 'CAST_NOTARGET' end
    end
    if on(TLO.Me.Sitting()) then
        r:command(s, '/stand')
    end
    if on(TLO.Window('SpellBookWnd').Open()) then
        r:command(s, '/book')
    end
    if not on(TLO.Me.Gem(text(r:read(s, 'nextspell')))()) then
        r:wait(1000, function() return not on(TLO.Me.Casting.ID()) end)
        r:call('memspells', text(r:read(s, 'nextspell')), text(r:read(s, 'spellmisc')))
        if not on(TLO.Me.XTarget(1).ID()) then
            r:wait(5000, function() return num(TLO.Me.GemTimer(text(r:read(s, 'nextspell')))())==0 end)
            r:wait(5000, function() return on(TLO.Me.SpellReady(text(r:read(s, 'nextspell')))()) end)
        end
    end
    if not on(TLO.Me.SpellReady(text(r:read(s, 'nextspell')))()) then
        do return 'CAST_NOTREADY' end
    end
    if num(TLO.Target.ID())~=num(r:read(s, 'nextid')) then
        if on(TLO.Me.Combat()) then
            r:command(s, '/squelch /attack off')
        end
        r:command(s, '/target id '..text(r:read(s, 'nextid')))
        r:wait(1000, function() return num(TLO.Target.ID())==num(r:read(s, 'nextid')) end)
        if num(TLO.Target.FeetWet())~=num(TLO.Me.FeetWet()) then
            do return 'CAST_NOTARGET' end
        end
        if on(TLO.Target.Hovering()) or on(TLO.Target.Type.Equal('Corpse')()) then
            do return 'CAST_NOTARGET' end
        end
    end
    if num(TLO.Target.ID())~=num(r:read(s, 'nextid')) then
        do return 'CAST_NOTARGET' end
    end
    if select(3,...)==1 and not Buffs.needed(r:get(s,'nextspell'),r:get(s,'nextid')) then return 'CAST_SKIPPED' end
    r:call('autocastmemorized', text(r:read(s, 'nextspell')))
    r:set(s, 'result', r.last)
    if eqi(text(r:read(s, 'result')), 'CAST_SUCCESS') then
        if on(r:read(s, 'acverbose')) then
            r:call('autonotify', text(r:read(s, 'nextspell'))..' => '..str(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Name()))
        else
            r:command(s, '/echo '..text(r:read(s, 'nextspell'))..' => '..str(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Name()))
        end
    end
    do return text(r:read(s, 'result')) end
    -- ----------------------------------------------------------------------------
    -- SUB: AutoVersionCheck
    -- ----------------------------------------------------------------------------
end

function M.autoversioncheck(r, ...)
    local s = r:frame({{'autoversion', 'int'}}, ...)
    if num(r:read(s, 'autoversion'))~=9 then
        r:command(s, '/echo AUTOSUBS VERSION MISMATCH')
        r:command(s, '/echo Update the matching class macro and auto_subs.inc together. Ending macro.')
        r:command(s, '/endmacro')
    end
    r:command(s, '/echo AutoSubs compatibility version 9')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: FindTarget
    -- ----------------------------------------------------------------------------
end

function M.findtarget(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'xt', 'int', 'local', '1')
    r:define(s, 'xtlow', 'int', 'local', text(r:read(s, 'autoassistat')))
    r:define(s, 'xtid', 'int', 'local', '0')
    if not on(TLO.Spawn('npc id '..text(r:read(s, 'autotargetid'))).ID()) and num(r:read(s, 'autotargetid'))~=0 then
        r:set(s, 'autotargetid', '0')
    end
    -- --Query XTarget to find hp percents
    for _i4 = 1, num(TLO.Me.XTarget()) do
        r:set(s, 'xt', _i4)
        if num(TLO.Me.XTarget(text(r:read(s, 'xt'))).PctHPs())<=num(r:read(s, 'xtlow')) and on(TLO.Spawn('id '..str(TLO.Me.XTarget(text(r:read(s, 'xt'))).ID())..' npc').ID()) then
            r:set(s, 'xtlow', str(TLO.Me.XTarget(text(r:read(s, 'xt'))).PctHPs()))
            r:set(s, 'xtid', str(TLO.Me.XTarget(text(r:read(s, 'xt'))).ID()))
        end
    end
    -- --Check target matches MA if not based off lowest hp in XTarget
    if num(TLO.Target.ID())~=num(TLO.Me.GroupAssistTarget.ID()) and num(TLO.Group.MainAssist.ID())~=num(TLO.Me.ID()) and num(r:read(s, 'autotargetid'))~=num(TLO.Me.GroupAssistTarget.ID()) and on(TLO.Spawn('id '..str(TLO.Me.GroupAssistTarget.ID())..' npc').ID()) then
        r:set(s, 'autotargetid', str(TLO.Me.GroupAssistTarget.ID()))
    elseif (not on(TLO.Group.MainAssist.ID()) or num(TLO.Group.MainAssist.ID())==num(TLO.Me.ID())) and on(TLO.Me.XTarget(1).ID()) and on(TLO.Spawn('NPC id '..text(r:read(s, 'xtid'))).ID()) then
        r:set(s, 'autotargetid', text(r:read(s, 'xtid')))
    end
    -- --Target the new target
    if num(TLO.Target.ID())~=num(r:read(s, 'autotargetid')) and on(TLO.Spawn('npc id '..text(r:read(s, 'autotargetid'))).ID()) then
        r:command(s, '/squelch /target id '..text(r:read(s, 'autotargetid')))
        r:wait(1000, function() return num(TLO.Target.ID())==num(r:read(s, 'autotargetid')) end)
    end
    -- --Determine Engage
    if not on(TLO.Me.Combat()) and on(TLO.Me.XTarget(1).ID()) and num(r:read(s, 'usemelee'))==1 and num(TLO.Spawn('npc id '..text(r:read(s, 'autotargetid'))).PctHPs())<=num(r:read(s, 'autoassistat')) and num(TLO.Spawn('npc id '..text(r:read(s, 'autotargetid'))).PctHPs())>0 and num(TLO.Target.ID())==num(r:read(s, 'autotargetid')) and on(TLO.Spawn('id '..text(r:read(s, 'autotargetid'))..' npc los radius '..text(r:read(s, 'autocampradius'))).ID()) then
        r:command(s, '/squelch /attack on')
        r:wait(1000, function() return on(TLO.Me.Combat()) end)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Engage Target
    -- ----------------------------------------------------------------------------
end

function M.engagetarget(r, ...)
    local s = r:frame({}, ...)
    if on(TLO.Me.State.Equal('FEIGN')()) then
        r:command(s, '/stand')
    end
    if on(TLO.Me.Combat()) and on(TLO.Me.XTarget(1).ID()) and num(r:read(s, 'usemelee'))==1 and num(TLO.Spawn('npc id '..text(r:read(s, 'autotargetid'))).PctHPs())>0 and num(TLO.Target.ID())==num(r:read(s, 'autotargetid')) and on(TLO.Stick.Status.Equal('OFF')()) then
        if num(TLO.Target.MaxRangeTo())*0.8>29 then
            r:command(s, '/stick 25 moveback loose uw')
        else
            r:command(s, '/stick '..tostring(num(TLO.Target.MaxRangeTo())*0.8)..' moveback loose uw')
        end
        r:wait(1000, function() return on(TLO.Stick.Active()) end)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: FindNumTargets
    -- ----------------------------------------------------------------------------
end

function M.findnumtargets(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'xt', 'int', 'local', '1')
    if not (r:entry(s, 'numoftargets')~=nil) then
        r:define(s, 'numoftargets', 'int', 'outer', '0')
    end
    r:set(s, 'numoftargets', '0')
    -- --Query XTarget to find npcs
    for _i5 = 1, num(TLO.Me.XTarget()) do
        r:set(s, 'xt', _i5)
        if on(TLO.Me.XTarget(text(r:read(s, 'xt'))).Type.Equal('NPC')()) then
            r:set(s, 'numoftargets', num(r:read(s, 'numoftargets'))+1)
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: MemSpells
    -- ----------------------------------------------------------------------------
end

function M.memspells(r, ...)
    local s = r:frame({{'memspell', 'string'}, {'memgem', 'int'}}, ...)
    if on(TLO.Me.Casting.ID()) then
        r:command(s, '/stopcast')
    end
    r:wait(2000, function() return not on(TLO.Me.Casting.ID()) end)
    if num(r:read(s, 'memgem'))<1 or num(r:read(s, 'memgem'))>num(TLO.Me.NumGems()) then
        r:command(s, '/echo Invalid spell gem '..text(r:read(s, 'memgem'))..'; '..str(TLO.Me.NumGems())..' gems available. Ending macro.')
        r:command(s, '/endmacro')
    end
    if not on(TLO.Me.Book(text(r:read(s, 'memspell')))()) then
        do return nil end
    end
    r:command(s, '/echo Memorizing '..text(r:read(s, 'memspell')))
    r:command(s, '/memspell '..text(r:read(s, 'memgem'))..' "'..text(r:read(s, 'memspell'))..'"')
    r:wait(10000, function() return on(TLO.Me.Gem(text(r:read(s, 'memgem'))).Name.Equal(text(r:read(s, 'memspell')))()) end)
    if not on(TLO.Me.Gem(text(r:read(s, 'memgem'))).Name.Equal(text(r:read(s, 'memspell')))()) then
        r:command(s, '/echo Memorization not confirmed for '..text(r:read(s, 'memspell'))..'.')
    end
    do return nil end
end

return M
