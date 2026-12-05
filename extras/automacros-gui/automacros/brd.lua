-- Generated from auto_BRD.mac; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local tlo = require('automacros.tlo')
local TLO, num, on, str, text, eqi, findi = tlo.TLO, tlo.num, tlo.on, tlo.str, tlo.text, tlo.eqi, tlo.findi
local Bard = require('automacros.bard')
local Catalog = require('automacros.ability_catalog')
local Buffs = require('automacros.buffs')
local Camp = require('automacros.camp')
local Safety = require('automacros.bard_safety')
local M = {}
M.events = {{'mezfailure','Your target cannot be mesmerized#*#'}, {'mezfailure','#1# is immune to mesmerization#*#'},
    {'mezbroken','#1# has been awakened by #2#.'}, {'slowfailure','Your target is immune to changes in its attack speed#*#'}}
M.events[#M.events+1]={'ccresist','Your target resisted the #1# spell#*#'}
M.binds = {}
M.chat = {}

M.binds.byos = 'bind_byos'
function M.bind_byos(r)
    local value = num(r:read(nil, 'bringyourownspells')) == 1 and 0 or 1
    r:set({}, 'changetoini', 1)
    r:set({}, 'bringyourownspells', value)
    r:command({}, '/echo Toggling Bring Your Own Spells to '..(value == 0 and 'OFF' or 'ON'))
end

function M.main(r, ...)
    local s = r:frame({}, ...)
    r:command(s, '/doevents flush')
    r:call('autoversioncheck', '9')
    r:call('varsetup')
    r:call('classvarsetup')
    r:call('aliassetup')
    r:call('classaliassetup')
    r:call('setupspells')
    if on(TLO.Cursor.ID()) then
        r:command(s, '/autoinventory')
    end
    ::mainloop::
    if on(TLO.Me.Zoning()) then
        r:call('zoning')
    end
    if num(r:read(s, 'changetoini'))==1 then
        r:call('inichanges')
    end
    if on(TLO.Cursor.ID()) then
        r:call('bagmodrods')
    end
    r:command(s, '/doevents')
    r:call('classmainloop')
    if on(TLO.Me.Hovering()) then
        r:call('deathsub')
    end
    if on(TLO.Spawn(text(r:read(s, 'followtoonname'))).ID()) and not on(TLO.MoveTo.Moving()) then
        r:call('followtoon')
    end
    if not on(TLO.Me.XTarget(1).ID()) then
        r:call('autocampcheck')
    end
    r:pace()
    goto mainloop
    do return nil end
end

function M.classmainloop(r, ...)
    Bard.updateSongItem(r)
    local focus,list=Bard.updateFocus(r)
    if Safety.escape(r,focus,list) then return end
    if Bard.defense(r) then return end
    if #list==0 then
        Camp.returnTick(r)
        if r.campMovement then return end
    end
    if #list>0 then
        if Bard.control(r,focus,list) then return end
        if Bard.engageFocus(r,focus) then return end
        if Bard.urgent(r) then return end
        if Bard.selo(r) then return end
        if (r:get({},'castready') or 0)==0 then r:call('combatsongs') end
    elseif Bard.refreshControl(r) then return
    elseif Catalog.refresh(r,'brd') then return
    elseif Bard.selo(r) then return
    elseif not on(TLO.Me.Invis()) then r:call('downtimesongs') end
    r:call('sitcheck')
end
function M.event_mezfailure(r) Bard.mezFailure(r) end
function M.event_mezbroken(r,line,name,breaker) Bard.mezBroken(r,name,breaker) end
function M.event_slowfailure(r) Bard.slowFailure(r) end
function M.event_ccresist(r,line,spell) Bard.resisted(r,line,spell) end

function M.classvarsetup(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'classversion', 'string', 'outer', '"1.1.0 released 2-28-2018"')
    r:define(s, 'spellgem', 'int', 'outer', '1')
    r:define(s, 'aurasong', 'string', 'outer', 'NULL')
    r:define(s, 'regensong', 'string', 'outer', 'NULL')
    r:define(s, 'song1', 'string', 'outer', 'NULL')
    r:define(s, 'song2', 'string', 'outer', 'NULL')
    r:define(s, 'song3', 'string', 'outer', 'NULL')
    r:define(s, 'song4', 'string', 'outer', 'NULL')
    r:define(s, 'song5', 'string', 'outer', 'NULL')
    r:define(s, 'slowsong', 'string', 'outer', 'NULL')
    r:define(s, 'bmsong', 'string', 'outer', 'NULL')
    r:define(s, 'mezsong', 'string', 'outer', 'NULL')
    r:define(s, 'aoemezsong', 'string', 'outer', 'NULL')
    r:define(s, 'aeslowsong', 'string', 'outer', 'NULL')
    if not (r:entry(s, 'castready')~=nil) then
        r:define(s, 'castready', 'timer', 'outer', '0')
    end
    r:define(s, 'bmsongtimer', 'timer', 'outer', '0')
    r:define(s, 'aeslowtimer', 'timer', 'outer', '0')
    r:define(s, 'darkswordtimer', 'timer', 'outer', '0')
    r:define(s, 'epicsword', 'string', 'outer', 'NULL')
    r:define(s, 'darksword', 'string', 'outer', 'NULL')
    -- -Config Options
    r:call('loadini', 'General', 'FollowToonName', 'string', 'NULLNULLNULLNULLNULL')
    r:call('loadini', 'General', 'UseFellowship', 'int', '0')
    r:call('loadini', 'General', 'UseMelee', 'int', '1')
    r:call('loadini', 'General', 'UseSlow', 'int', '1')
    r:call('loadini', 'General', 'UseMez', 'int', '1')
    r:call('loadini', 'General', 'InstantRelease', 'int', '0')
    r:call('loadini', 'General', 'ReturnToCamp', 'int', '0')
    r:call('loadini', 'General', 'AutoAssistAt', 'int', '98')
    r:call('loadini', 'General', 'BringYourOwnSpells', 'int', '0')
    r:call('loadini', 'General', 'AutoCampRadius', 'int', '60')
    -- -Setup Item Variables
    if on(TLO.FindItem('Darkened Breath of Harmony').ID()) then
        r:set(s, 'darksword', 'Darkened Breath of Harmony')
    end
    if on(TLO.FindItem('Prismatic Dragon Blade').ID()) then
        r:set(s, 'epicsword', 'Prismatic Dragon Blade')
    elseif on(TLO.FindItem('Blade of Vesagran').ID()) then
        r:set(s, 'epicsword', 'Blade of Vesagran')
    end
    do return nil end
end

function M.classaliassetup(r, ...)
    local s = r:frame({}, ...)
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: AESongs
    -- ----------------------------------------------------------------------------
end

-- Area mez is intentionally disabled; use targeted add control instead.
function M.aesongs(r, ...) end

function M.combatsongs(r, ...)
    local s = r:frame({}, ...)
    -- In Combat
    if on(r:abilityReady('"Reflexive Rejoinder"')) and num(TLO.Me.PctEndurance())>10 and num(TLO.Group.Member(str(TLO.Spawn('group cleric').CleanName())).PctMana())<50 and num(TLO.Group.Member(str(TLO.Spawn('group cleric').CleanName())).PctMana())>=1 then
        r:command(s, '/docommand /doability "Reflexive Rejoinder"')
        r:wait(800, function() return not on(r:abilityReady('"Reflexive Rejoinder"')) end)
    end
    Bard.scheduleCombat(r)
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DowntimeSongs
    -- ----------------------------------------------------------------------------
end

function M.downtimesongs(r, ...)
    local s = r:frame({}, ...)
    -- Out of Combat
    if not on(TLO.Spell(str(TLO.Me.Aura(1)())).ID()) and not on(TLO.Me.Moving()) and not on(TLO.Me.Invis()) and not on(TLO.Me.Sitting()) and on(TLO.Me.State.NotEqual('FEIGN')()) and num(r:read(s, 'castready'))==0 and not on(TLO.Me.Combat()) and num(TLO.Me.XTarget())==0 and on(TLO.Me.Gem(text(r:read(s, 'aurasong')))()) then
        r:call('songqueue', text(r:read(s, 'aurasong')))
    elseif not on(TLO.Me.Moving()) and not on(TLO.Me.Invis()) and on(TLO.Me.State.NotEqual('FEIGN')()) and num(r:read(s, 'castready'))==0 and not on(TLO.Me.Combat()) and num(TLO.Me.XTarget())==0 then
        Bard.scheduleCombat(r,true)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SongQueue
    -- ----------------------------------------------------------------------------
end

function M.songitem(r,item) return Bard.songItem(r,item) end

function M.songqueue(r, ...)
    local s = r:frame({{'nextsong', 'string'}}, ...)
    if not Buffs.songAllowed(r:get(s,'nextsong')) then return end
    if r:get(s,'nextsong')==r:get({},'slowsong') and Buffs.targetBlocked(r:get(s,'nextsong')) then return end
    if not on(TLO.Me.Gem(text(r:read(s, 'nextsong')))()) then
        do return nil end
    end
    if on(TLO.Me.Casting.ID()) then
        r:command(s, '/stopcast')
    end
    r:wait(1000, function() return not on(TLO.Me.Casting.ID()) end)
    -- A held/repeating bard song can keep Casting.ID occupied even after
    -- castready expires. This existing inter-song pause is a safe AA slot.
    if Bard.selo(r) then r:wait(100) end
    Bard.beforeSong(r, r:get(s, "nextsong"))
    r:command(s, '/cast '..str(TLO.Me.Gem(text(r:read(s, 'nextsong')))()))
    r:set(s, 'castready', tostring((num(TLO.Spell(text(r:read(s, 'nextsong'))).MyCastTime.Raw())/100)+5))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SetupSpells
    -- ----------------------------------------------------------------------------
end

function M.setupspells(r, ...)
    local s = r:frame({}, ...)
    -- ---SONG 1
    Catalog.select(r,'brd','song1')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'song1')))()) and on(TLO.Me.Book(text(r:read(s, 'song1')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'song1',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'song1')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---SONG 2
    Catalog.select(r,'brd','song2')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'song2')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'song2',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'song2')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---SONG 3
    Catalog.select(r,'brd','song3')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'song3')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'song3',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'song3')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---SONG 4
    Catalog.select(r,'brd','song4')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'song4')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'song4',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'song4')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---SONG 5
    Catalog.select(r,'brd','song5')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'song5')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'song5',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'song5')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- --Broken Mirror Song
    Catalog.select(r,'brd','bmsong')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'bmsong')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'bmsong',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'bmsong')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- Single-target mez replaces the indiscriminate area mez gem.
    Bard.configureMez(r)
    -- ---Aura Song
    Catalog.select(r,'brd','aurasong')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'aurasong')))()) and on(TLO.Me.Book(text(r:read(s, 'aurasong')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'aurasong',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'aurasong')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- Select actually learned and memorized slow ranks from the catalog.
    Bard.configureControl(r,'slow',false)
    Bard.configureControl(r,'areaSlow',false)
    -- ---Regen Song
    Catalog.select(r,'brd','regensong')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'regensong')))()) and on(TLO.Me.Book(text(r:read(s, 'regensong')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'regensong',r:get({},'spellgem'),'brd')
    end
    if on(TLO.Me.Book(text(r:read(s, 'regensong')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    Bard.controlSetupComplete(r)
    Catalog.complete(r,'brd')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: INIChanges
    -- ----------------------------------------------------------------------------
end

function M.inichanges(r, ...)
    local s = r:frame({}, ...)
    r:set(s, 'changetoini', '0')
    r:call('setini', 'General', 'acverbose', 'int', text(r:read(s, 'acverbose')))
    r:call('setini', 'General', 'FollowToonName', 'string', text(r:read(s, 'followtoonname')))
    r:call('setini', 'General', 'UseFellowship', 'int', text(r:read(s, 'usefellowship')))
    r:call('setini', 'General', 'UseMelee', 'int', text(r:read(s, 'usemelee')))
    r:call('setini', 'General', 'UseSlow', 'int', text(r:read(s, 'useslow')))
    r:call('setini', 'General', 'UseMez', 'int', text(r:read(s, 'usemez')))
    r:call('setini', 'General', 'InstantRelease', 'int', text(r:read(s, 'instantrelease')))
    r:call('setini', 'General', 'ReturnToCamp', 'int', text(r:read(s, 'returntocamp')))
    r:call('setini', 'General', 'BringYourOwnSpells', 'int', text(r:read(s, 'bringyourownspells')))
    r:call('setini', 'General', 'AutoCampRadius', 'int', text(r:read(s, 'autocampradius')))
    do return nil end
end

return M
