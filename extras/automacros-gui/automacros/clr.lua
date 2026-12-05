-- Generated from auto_CLR.mac; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local tlo = require('automacros.tlo')
local Named=require('automacros.named')
local TLO, num, on, str, text, eqi, findi = tlo.TLO, tlo.num, tlo.on, tlo.str, tlo.text, tlo.eqi, tlo.findi
local Tank = require('automacros.tank')
local Catalog = require('automacros.ability_catalog')
local Buffs = require('automacros.buffs')
local Cast = require('automacros.cast')
local Survival = require('automacros.cleric_survival')
local Melee=require('automacros.cleric_melee')
local mq = require('mq')
local M = {}
M.events = {}
M.binds = {}
M.chat = {}

M.chat[#M.chat+1] = 'group'
M.chat[#M.chat+1] = 'tell'
M.chat[#M.chat+1] = 'raid'
M.events[#M.events+1] = {'gomana', 'You have been granted a gift of#*#'}
M.events[#M.events+1] = {'gomoff', 'Your gift of#*#mana fades.'}
M.events[#M.events+1] = {'buff', 'Your #1# spell has worn off of #*#.'}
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
    Melee.guard(r)
    local casts=r.counts.castRequests
    local s = r:frame({}, ...)
    r:call('tankchangecheck')
    r:call('configheal')
    if Survival.critical(r) then
        if r.counts.castRequests>casts then Melee.afterHeal(r) end
        return
    end
    if Tank.priorityHeal(r, s) then
        Melee.report(r,'priority-tank-heal')
        if r.counts.castRequests>casts then Melee.afterHeal(r) end
        return
    end
    if Tank.priorityPullerHeal(r,s) then
        if r.counts.castRequests>casts then Melee.afterHeal(r) end
        return
    end
    if Tank.healingLock(r) then
        Melee.stop(r)
        Tank.lockedHeal(r)
        if r.counts.castRequests>casts then Melee.afterHeal(r) end
        return
    end
    if Survival.support(r) then return end
    if Catalog.refresh(r,'clr') then return end
    r:call('extraheal')
    if on(TLO.Me.Song('"Touch of the Divine"').ID()) then
        r:call('dalogic')
    end
    if (num(TLO.Me.PctAggro())>90 or num(TLO.Me.XTarget(2).PctAggro())>90 or num(TLO.Me.XTarget(3).PctAggro())>90) and (num(TLO.Me.PctHPs())<=num(r:read(s, 'grouphealpoint'))) and (not on(TLO.Me.Buff('Sanctuary').ID())) then
        r:call('aggrocheck')
    end
    if not on(TLO.Me.Casting.ID()) and (Melee.inCombat() or not on(TLO.Me.Invis())) then
        r:call('healxt')
    end
    if not on(TLO.Me.Casting.ID()) and (Melee.inCombat() or not on(TLO.Me.Invis())) then
        r:call('healgroup')
    end
    if (num(r:read(s, 'autorez'))==1) and (not on(TLO.Me.Moving())) and (not on(TLO.Me.Invis())) and not on(TLO.Me.Hovering()) then
        r:call('rezcheck')
    end
    if (num(TLO.Me.PctMana())<=98) and not on(TLO.Me.Moving()) and not on(TLO.Me.Invis()) then
        r:call('medtime')
    end
    if (num(TLO.Me.PctMana())>=30) and (not on(TLO.Me.Casting.ID())) and (not Melee.inCombat()) and (not on(TLO.Me.Invis())) and not on(TLO.MoveTo.Moving()) and not on(TLO.Group.Member(text(r:read(s, 'tankname'))).Hovering()) and on(TLO.Group.Member(text(r:read(s, 'tankname'))).Type.NotEqual('Corpse')()) and num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())>=1 and num(r:read(s, 'buffrecasttimer'))==0 then
        r:call('buffcheck')
    end
    if (num(TLO.Me.PctMana())>=30) and (not on(TLO.Me.Casting.ID())) and (not Melee.inCombat()) and (not on(TLO.Me.Invis())) and not on(TLO.MoveTo.Moving()) and num(r:read(s, 'groupbufftimer'))==0 then
        r:call('buffgroup')
    end
    if r.counts.castRequests==casts then Melee.tick(r)
    else
        Melee.report(r,'healing-or-support-cast')
        Melee.afterHeal(r) -- reacquire after the heal; never move or request a second cast
    end
    do return nil end
end

function M.classvarsetup(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'classversion', 'string', 'outer', '"5.0 / compatibility 9.1"')
    Tank.initialize(r, s)
    -- -Declare spell variables
    r:define(s, 'spellgem', 'int', 'outer', '1')
    r:define(s, 'promgem', 'int', 'outer', '0')
    r:define(s, 'divinegem', 'int', 'outer', '0')
    r:define(s, 'wardspell', 'string', 'outer', 'NULL')
    r:define(s, 'remedyheal1', 'string', 'outer', 'NULL')
    r:define(s, 'remedyheal2', 'string', 'outer', 'NULL')
    r:define(s, 'patchheal', 'string', 'outer', 'NULL')
    r:define(s, 'patchheal2', 'string', 'outer', 'NULL')
    r:define(s, 'groupfastheal', 'string', 'outer', 'NULL')
    r:define(s, 'groupheal', 'string', 'outer', 'NULL')
    r:define(s, 'promheal', 'string', 'outer', 'NULL')
    r:define(s, 'bigheal1', 'string', 'outer', 'NULL')
    r:define(s, 'bigheal2', 'string', 'outer', 'NULL')
    r:define(s, 'yaulpspell', 'string', 'outer', 'NULL')
    r:define(s, 'stunnuke', 'string', 'outer', 'NULL')
    r:define(s, 'healnuke1', 'string', 'outer', 'NULL')
    r:define(s, 'healnuke2', 'string', 'outer', 'NULL')
    r:define(s, 'nukeheal1', 'string', 'outer', 'NULL')
    r:define(s, 'nukeheal2', 'string', 'outer', 'NULL')
    r:define(s, 'healpoint', 'int', 'outer', '80')
    r:define(s, 'grouphealpoint', 'int', 'outer', '75')
    r:define(s, 'bighealpoint', 'int', 'outer', '60')
    r:define(s, 'patchhealpoint', 'int', 'outer', '44')
    r:define(s, 'patchheal2point', 'int', 'outer', '34')
    r:define(s, 'clickhealpoint', 'int', 'outer', '35')
    r:define(s, 'reversenpcid', 'int', 'outer', '0')
    r:define(s, 'reztimer', 'timer', 'outer', '0')
    r:define(s, 'hottimer', 'timer', 'outer', '0')
    r:define(s, 'bufftimer', 'timer', 'outer', '0')
    r:define(s, 'groupbufftimer', 'timer', 'outer', '0')
    r:define(s, 'ReverseDS', 'string', 'outer', 'NULL')
    r:define(s, 'SelfBuff', 'string', 'outer', 'NULL')
    r:define(s, 'GroupHPBuff', 'string', 'outer', 'NULL')
    r:define(s, 'GroupBuff', 'string', 'outer', 'NULL')
    r:define(s, 'TankBuff', 'string', 'outer', 'NULL')
    r:define(s, 'GroupVieBuff', 'string', 'outer', 'NULL')
    r:define(s, 'GroupSymbolBuff', 'string', 'outer', 'NULL')
    r:define(s, 'StunLevel', 'int', 'outer', '0')
    r:define(s, 'SymbolBuff', 'string', 'outer', 'NULL')
    r:define(s, 'HPBuff', 'string', 'outer', 'NULL')
    r:define(s, 'aurabuff1', 'string', 'outer', 'NULL')
    r:define(s, 'aurabuff2', 'string', 'outer', 'NULL')
    r:define(s, 'DivineBuff', 'string', 'outer', 'NULL')
    r:define(s, 'NoCures', 'int', 'outer', '0')
    r:define(s, 'PromisedTimer', 'timer', 'outer', '0')
    r:define(s, 'GroupBuffRecast', 'int', 'outer', '0')
    r:define(s, 'GroupDeBuffed', 'int', 'outer', '0')
    r:define(s, 'TankBuffRecast', 'int', 'outer', '0')
    r:define(s, 'DivineBuffRecast', 'int', 'outer', '0')
    r:define(s, 'SymbolBuffRecast', 'int', 'outer', '0')
    r:define(s, 'HPBuffRecast', 'int', 'outer', '0')
    r:define(s, 'ShiningBuffRecast', 'int', 'outer', '0')
    r:define(s, 'GroupVieBuffRecast', 'int', 'outer', '0')
    r:define(s, 'BuffRecastTimer', 'timer', 'outer', '0')
    r:define(s, 'ClickHealTimer', 'timer', 'outer', '0')
    r:define(s, 'CureTimer', 'timer', 'outer', '0')
    r:define(s, 'healspellrange', 'int', 'outer', '200')
    r:define(s, 'promhealrange', 'int', 'outer', '200')
    r:define(s, 'grouphealrange', 'int', 'outer', '100')
    r:define(s, 'GoMana', 'int', 'outer', '0')
    r:define(s, 'Emeralds', 'int', 'outer', '0')
    r:define(s, 'Pearls', 'int', 'outer', '0')
    r:define(s, 'TankBuffMatch', 'string', 'outer', 'NULL')
    r:define(s, 'epicshield', 'string', 'outer', 'NULL')
    r:define(s, 'epicwand', 'string', 'outer', 'NULL')
    r:define(s, 'cleanaura1', 'string', 'outer', 'NULL')
    r:define(s, 'cleanaura2', 'string', 'outer', 'NULL')
    r:define(s, 'extrahealcasttime', 'timer', 'outer', '0')
    r:define(s, 'oldtank', 'string', 'outer', 'NULL')
    r:define(s, 'newtank', 'int', 'outer', '0')
    r:define(s, 'DurationMod', 'float', 'outer', '1')
    -- -Grab Options from INI
    r:call('loadini', 'Spells', 'mountitem', 'string', 'Bracelet of the Severed Hand')
    r:call('loadini', 'General', 'AutoRez', 'int', '1')
    r:call('loadini', 'General', 'pethealpoint', 'int', '0')
    r:call('loadini', 'General', 'tbmhealpoint', 'int', '65')
    r:call('loadini', 'General', 'raidhealpoint', 'int', '65')
    r:call('loadini', 'General', 'Manatonuke', 'int', '40')
    r:call('loadini', 'General', 'usepromheals', 'int', '1')
    r:call('loadini', 'General', 'DivineBuffOn', 'int', '0')
    r:call('loadini', 'General', 'usedruid', 'int', '0')
    r:call('loadini', 'General', 'FollowToonName', 'string', 'NULLNULLNULLNULLNULL')
    r:call('loadini', 'General', 'ReturnToCamp', 'int', '0')
    r:call('loadini', 'General', 'AutoCampRadius', 'int', '30')
    r:call('loadini', 'General', 'UseFellowship', 'int', '1')
    r:call('loadini', 'General', 'InstantRelease', 'int', '1')
    r:call('loadini', 'General', 'qmtarget', 'int', '0')
    r:call('loadini', 'General', 'UseMelee', 'int', '0')
    r:call('loadini', 'General', 'AutoAssistAt', 'int', '98')
    r:call('loadini', 'General', 'BringYourOwnSpells', 'int', '0')
    -- -Set Variables for Character
    if num(TLO.Me.AltAbility('Spell Casting Reinforcement').Rank())==1 then
        r:set(s, 'DurationMod', '1.15')
    end
    if num(TLO.Me.AltAbility('Spell Casting Reinforcement').Rank())==2 then
        r:set(s, 'DurationMod', '1.3')
    end
    if num(TLO.Me.AltAbility('Spell Casting Reinforcement').Rank())==3 then
        r:set(s, 'DurationMod', '1.5')
    end
    if num(TLO.Me.AltAbility('Spell Casting Reinforcement').Rank())==4 then
        r:set(s, 'DurationMod', '1.7')
    end
    if num(TLO.Me.AltAbility('Spell Casting Reinforcement').Rank())==5 then
        r:set(s, 'DurationMod', '1.9')
    end
    if on(TLO.FindItem('Harmony of the Soul').ID()) then
        r:set(s, 'epicshield', 'Harmony of the Soul')
    elseif on(TLO.FindItem('Aegis of Superior Divinity').ID()) then
        r:set(s, 'epicshield', 'Aegis of Superior Divinity')
    end
    if on(TLO.FindItem('Water Sprinkler of Nem Ankh').ID()) then
        r:set(s, 'epicwand', 'Water Sprinkler of Nem Ankh')
    end
    r:set(s, 'Emeralds', str(TLO.FindItem('=Emerald').StackCount()))
    r:set(s, 'Pearls', str(TLO.FindItem('=Pearl').StackCount()))
    if not on(TLO.FindItem(text(r:read(s, 'mountitem'))).ID()) then
        r:command(s, '/echo No mount detected will sit and stand only')
    end
    if on(TLO.MakeCamp.Status.Equal('ON')()) then
        r:command(s, '/makecamp off')
    end
    if num(r:read(s, 'returntocamp'))==1 then
        r:command(s, '/echo Warning: Cleric is set to Camp')
    end
    do return nil end
    -- ALIASES for ingame commands
end

-- Flip a 0/1 setting and mark the INI for saving; returns the new value.
local function toggle(r, name)
    local value = num(r:read(nil, name)) == 1 and 0 or 1
    r:set({}, name, value)
    r:set({}, 'changetoini', 1)
    return value
end
local function onOff(value) return value == 0 and 'OFF' or 'ON' end
-- Divine buff and Promised heals share the last gems: whichever is toggled
-- takes the last slot unless the other spell already occupies it.
local function sharedGem(r, gem, other)
    local slots = num(r:read(nil, 'spellslots'))
    r:set({}, gem, num(TLO.Me.Gem(text(r:read(nil, other)))()) == slots and slots - 1 or slots)
end
M.binds.divinebuff = 'bind_divinebuff'
function M.bind_divinebuff(r)
    local value = toggle(r, 'divinebuffon')
    sharedGem(r, 'divinegem', 'promheal')
    r:command({}, '/echo Toggling '..text(r:read(nil, 'divinebuff'))..' to '..onOff(value))
end
M.binds.promised = 'bind_promised'
function M.bind_promised(r)
    local value = toggle(r, 'usepromheals')
    sharedGem(r, 'promgem', 'divinebuff')
    r:command({}, '/echo Toggling Promised Heals to '..onOff(value))
end
M.binds.autorez = 'bind_autorez'
function M.bind_autorez(r)
    r:command({}, '/echo Setting AutoRez to '..onOff(toggle(r, 'autorez')))
end
M.binds.usedruid = 'bind_usedruid'
function M.bind_usedruid(r)
    r:command({}, '/echo Setting Use Druid Buffs to '..onOff(toggle(r, 'usedruid')))
end
M.binds.qmtarget = 'bind_qmtarget'
function M.bind_qmtarget(r)
    local id = num(TLO.Spawn('id '..str(TLO.Target.ID())..' group').ID()) ~= 0 and num(TLO.Target.ID()) or 0
    r:set({}, 'changetoini', 1)
    r:set({}, 'qmtarget', id)
    r:command({}, '/echo Toggling Quiet Miracle on Cast on '..(id == 0 and 'Noone' or str(TLO.Spawn('id '..id).CleanName())))
end
M.binds.byos = 'bind_byos'
function M.bind_byos(r)
    r:command({}, '/echo Toggling Bring Your Own Spells to '..onOff(toggle(r, 'bringyourownspells')))
end

function M.classaliassetup(r, ...)
    local s = r:frame({}, ...)
    -- -Alias setup for Ini
    r:command(s, '/noparse /alias /manatonuke /multiline ; /varset changetoini 1 ; /docommand /varset Manatonuke')
    r:command(s, '/noparse /alias /pethealpoint /multiline ; /varset changetoini 1 ; /docommand /varset pethealpoint')
    r:command(s, '/noparse /alias /tbmhealpoint /multiline ; /varset changetoini 1 ; /docommand /varset tbmhealpoint')
    r:command(s, '/noparse /alias /raidhealpoint /multiline ; /varset changetoini 1 ; /docommand /varset raidhealpoint')
    r:command(s, '/noparse /alias /mountitem /multiline ; /varset changetoini 1 ; /docommand /varset mountitem')
    r:command(s, '/noparse /alias /newtank /docommand /varset newtank 1')
    r:command(s, '/noparse /alias /nocures /multiline ; /docommand /varset NoCures 1 ; /echo WILL NOT CAST ANY CURES')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: INIChanges
    -- ----------------------------------------------------------------------------
end

function M.inichanges(r, ...)
    local s = r:frame({}, ...)
    r:set(s, 'changetoini', '0')
    r:call('setini', 'General', 'FollowToonName', 'string', text(r:read(s, 'followtoonname')))
    r:call('setini', 'General', 'acverbose', 'int', text(r:read(s, 'acverbose')))
    r:call('setini', 'General', 'usepromheals', 'int', text(r:read(s, 'usepromheals')))
    r:call('setini', 'General', 'DivineBuffOn', 'int', text(r:read(s, 'divinebuffon')))
    r:call('setini', 'General', 'AutoRez', 'int', text(r:read(s, 'autorez')))
    r:call('setini', 'General', 'pethealpoint', 'int', text(r:read(s, 'pethealpoint')))
    r:call('setini', 'General', 'tbmhealpoint', 'int', text(r:read(s, 'tbmhealpoint')))
    r:call('setini', 'General', 'raidhealpoint', 'int', text(r:read(s, 'raidhealpoint')))
    r:call('setini', 'General', 'UseFellowship', 'int', text(r:read(s, 'usefellowship')))
    r:call('setini', 'General', 'InstantRelease', 'int', text(r:read(s, 'instantrelease')))
    r:call('setini', 'General', 'ReturnToCamp', 'int', text(r:read(s, 'returntocamp')))
    r:call('setini', 'General', 'AutoCampRadius', 'int', text(r:read(s, 'autocampradius')))
    r:call('setini', 'General', 'qmtarget', 'int', text(r:read(s, 'qmtarget')))
    r:call('setini', 'General', 'UseMelee', 'int', text(r:read(s, 'usemelee')))
    r:call('setini', 'General', 'BringYourOwnSpells', 'int', text(r:read(s, 'bringyourownspells')))
    if num(r:read(s, 'manatonuke'))<20 then
        r:command(s, '/echo Invalid Manatonuke value must be above 20 - Setting 100 to disable')
        r:set(s, 'Manatonuke', '100')
    else
        r:call('setini', 'General', 'Manatonuke', 'int', text(r:read(s, 'manatonuke')))
    end
    r:call('setini', 'General', 'usedruid', 'int', text(r:read(s, 'usedruid')))
    r:call('setini', 'Spells', 'mountitem', 'string', text(r:read(s, 'mountitem')))
    do return nil end
end

function M.setupspells(r, ...)
    local s = r:frame({}, ...)
    if num(TLO.Me.Level())>=101 then
        Catalog.setupClericCombat(r)
    else
    -- ---Ward Spell Slot 1 or Heal over time for low level
    Catalog.select(r,'clr','wardspell')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'wardspell')))()) and on(TLO.Me.Book(text(r:read(s, 'wardspell')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'wardspell',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'wardspell')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---Remedy Slot 2 and 3
    Catalog.select(r,'clr','remedyheal1')
    Catalog.select(r,'clr','remedyheal2')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'remedyheal1')))()) and on(TLO.Me.Book(text(r:read(s, 'remedyheal1')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'remedyheal1',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'remedyheal1')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'remedyheal2')))()) and on(TLO.Me.Book(text(r:read(s, 'remedyheal2')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'remedyheal2',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'remedyheal2')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---Patch Heals Slot 4
    Catalog.select(r,'clr','patchheal')
    Catalog.select(r,'clr','patchheal2')
    if r:get({},'patchheal2')~='NULL' then
        r:set({},'patchhealpoint',44);r:set({},'patchheal2point',34)
    end
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'patchheal')))()) and on(TLO.Me.Book(text(r:read(s, 'patchheal')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'patchheal',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'patchheal')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'patchheal2')))()) and on(TLO.Me.Book(text(r:read(s, 'patchheal2')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'patchheal2',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'patchheal2')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---Group Heals Slot 5
    Catalog.select(r,'clr','groupheal')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'groupheal')))()) and on(TLO.Me.Book(text(r:read(s, 'groupheal')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'groupheal',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'groupheal')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---Group Fast Heal 103+ Only
    Catalog.select(r,'clr','groupfastheal')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'groupfastheal')))()) and on(TLO.Me.Book(text(r:read(s, 'groupfastheal')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'groupfastheal',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'groupfastheal')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---Yaulp Setup Pre-91 AA
    Catalog.select(r,'clr','yaulpspell')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'yaulpspell')))()) and on(TLO.Me.Book(text(r:read(s, 'yaulpspell')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'yaulpspell',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'yaulpspell')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- ---Renewal Big Heal Lines
    Catalog.select(r,'clr','bigheal1')
    Catalog.select(r,'clr','bigheal2')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'bigheal1')))()) and on(TLO.Me.Book(text(r:read(s, 'bigheal1')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'bigheal1',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'bigheal1')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${bigheal2}]}&&${Me.Book[${bigheal2}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${bigheal2}" ${spellgem}
    -- /if (${Me.Book[${bigheal2}]}) /varcalc spellgem ${spellgem}+1
    -- ---Heal Tank and Nuke Tanks Target
    Catalog.select(r,'clr','healnuke1')
    Catalog.select(r,'clr','healnuke2')
    if not on(TLO.Me.Gem(text(r:read(s, 'spellgem'))).Name.Equal(text(r:read(s, 'healnuke1')))()) and on(TLO.Me.Book(text(r:read(s, 'healnuke1')))()) and num(r:read(s, 'bringyourownspells'))~=1 then
        Catalog.mem(r,'healnuke1',r:get({},'spellgem'),'clr')
    end
    if on(TLO.Me.Book(text(r:read(s, 'healnuke1')))()) then
        r:set(s, 'spellgem', num(r:read(s, 'spellgem'))+1)
    end
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${healnuke2}]}&&${Me.Book[${healnuke2}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${healnuke2}" ${spellgem}
    -- /if (${Me.Book[${healnuke2}]}) /varcalc spellgem ${spellgem}+1
    end
    -- ---Nuke Target and Heal Tank - DISABLED Auto mem
    Catalog.select(r,'clr','nukeheal1')
    Catalog.select(r,'clr','nukeheal2')
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${nukeheal1}]}&&${Me.Book[${nukeheal1}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${nukeheal1}" ${spellgem}
    -- /if (${Me.Book[${nukeheal1}]}) /varcalc spellgem ${spellgem}+1
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${nukeheal2}]}&&${Me.Book[${nukeheal2}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${nukeheal2}" ${spellgem}
    -- /if (${Me.Book[${nukeheal2}]}) /varcalc spellgem ${spellgem}+1
    -- ---Stun Nukes - DISABLED Auto mem
    Catalog.select(r,'clr','stunnuke')
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${stunnuke}]}&&${Me.Book[${stunnuke}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${stunnuke}" ${spellgem}
    -- /if (${Me.Book[${stunnuke}]}) /varcalc spellgem ${spellgem}+1
    -- ---Promised Heals
    Catalog.select(r,'clr','promheal')
    if num(r:read(s, 'divinebuffon'))==1 then
        r:set(s, 'promgem', num(r:read(s, 'spellslots'))-1)
    else
        r:set(s, 'promgem', text(r:read(s, 'spellslots')))
    end
    -- --Group Buff All Levels starts at 45
    Catalog.select(r,'clr','GroupHPBuff')
    -- --Self Buff for Mana Regen and armor
    Catalog.select(r,'clr','SelfBuff')
    -- --Tank Buff Traditionally Shining Series of Buffs
    Catalog.select(r,'clr','TankBuff')
    r:set(s, 'TankBuffMatch', 'Shining Defense')
    -- --Group Vie Buff
    Catalog.select(r,'clr','GroupVieBuff')
    -- --Aura Buffs
    Catalog.select(r,'clr','aurabuff1')
    Catalog.select(r,'clr','aurabuff2')
    -- --Divine Buffs REQUIRES extra spell slot because of the 90s recast
    Catalog.select(r,'clr','DivineBuff')
    -- --Reverse Damage Shield
    Catalog.select(r,'clr','ReverseDS')
    -- --Symbols
    Catalog.select(r,'clr','SymbolBuff')
    -- --Group Symbols
    Catalog.select(r,'clr','GroupSymbolBuff')
    -- --Single Target HP Buffs
    Catalog.select(r,'clr','HPBuff')
    -- -Divine/Promised Gem Setup
    if on(TLO.Me.Gem(text(r:read(s, 'divinebuff')))()) then
        r:set(s, 'divinegem', str(TLO.Me.Gem(text(r:read(s, 'divinebuff')))()))
    end
    if on(TLO.Me.Gem(text(r:read(s, 'promheal')))()) then
        r:set(s, 'promgem', str(TLO.Me.Gem(text(r:read(s, 'promheal')))()))
    end
    if num(r:read(s, 'divinebuffon'))==1 and not on(TLO.Me.Gem(text(r:read(s, 'divinebuff')))()) then
        r:set(s, 'divinegem', num(r:read(s, 'spellslots'))-1)
        r:set(s, 'promgem', text(r:read(s, 'spellslots')))
        Catalog.mem(r,'DivineBuff',r:get({},'divinegem'),'clr')
        Catalog.mem(r,'promheal',r:get({},'promgem'),'clr')
    elseif num(r:read(s, 'usepromheals'))==1 and not on(TLO.Me.Gem(text(r:read(s, 'promheal')))()) then
        r:set(s, 'promgem', text(r:read(s, 'spellslots')))
        Catalog.mem(r,'promheal',r:get({},'promgem'),'clr')
    end
    -- -Setup Group Buff
    if num(r:read(s, 'usedruid'))==1 then
        r:set(s, 'GroupBuff', text(r:read(s, 'groupsymbolbuff')))
    else
        r:set(s, 'GroupBuff', text(r:read(s, 'grouphpbuff')))
    end
    Catalog.complete(r,'clr')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: ExtraHeal - Extra Actions to Perform
    -- ----------------------------------------------------------------------------
end

function M.extraheal(r, ...)
    if Tank.healingLock(r) then return end
    local s = r:frame({}, ...)
    if (num(r:read(s, 'numoftargets'))>2 or Named.isNamed(TLO.Me.XTarget(1))) and not on(TLO.Me.Casting.ID()) and num(r:read(s, 'extrahealcasttime'))==0 and on(TLO.Me.XTarget(1).ID()) then
        r:set(s, 'extrahealcasttime', '20')
        -- ---First Line of Defence
        if on(TLO.Me.AltAbilityReady(1470)()) and Buffs.aaAllowed(1470) then
            Survival.activate(r,1470,'hard-fight-spire')
        elseif on(TLO.Me.AltAbilityReady(8500)()) and Buffs.aaAllowed(8500) then
            r:call('aanow', '8500')
        elseif (not on(TLO.Me.Buff('Healing Frenzy').ID()) and on(TLO.Me.AltAbilityReady(997)())) and Buffs.aaAllowed(997) then
            r:call('aanow', '997')
        elseif on(TLO.Me.AltAbilityReady(38)()) and Buffs.aaAllowed(38) then
            Survival.activate(r,38,'group-recovery')
            -- ---Second Ability to go with First Line
        elseif (not on(TLO.Me.Buff('Channeling the Divine').ID()) and on(TLO.Me.AltAbilityReady(515)())) and Buffs.aaAllowed(515) then
            r:call('aanow', '515')
        elseif (not on(TLO.Me.Buff('Improved Twincast').ID()) and on(TLO.Me.AltAbilityReady(706)())) and Buffs.aaAllowed(706) then
            r:call('aanow', '706')
        elseif on(TLO.Me.AltAbilityReady(6488)()) and Buffs.aaAllowed(6488) then
            r:call('aanow', '6488')
        end
    end
    if on(TLO.Group()) and on(tlo.window(TLO.Window('MMGW_ManageWnd').Child('MMGW_SuspendButton')).Enabled()) and on(TLO.Mercenary.State.Equal('DEAD')()) then
        r:command(s, '/notify MMGW_ManageWnd MMGW_SuspendButton LeftMouseUp')
        r:wait(2000, function() return on(TLO.Spawn('mercenary '..str(TLO.Group.Member(1).ID())).ID()) end)
    end
    if (on(TLO.MoveTo.Moving()) or on(TLO.Stick.Status.Equal('ON')()) or on(TLO.AdvPath.Following())) and on(TLO.Me.Buff('Selo').ID()) and on(TLO.Me.Mount.ID()) and not on(TLO.Me.XTarget(1).ID()) then
        r:command(s, '/dismount')
    end
    if num(r:read(s, 'usemelee'))==1 and on(TLO.Me.Mount.ID()) then
        r:command(s, '/dismount')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: ConfigHeal
    -- ----------------------------------------------------------------------------
end

function M.configheal(r, ...)
    local s = r:frame({}, ...)
    if num(TLO.Select(str(TLO.Zone.ID())..',795,796')())==0 and not on(TLO.Raid.Members()) then
        if num(TLO.Me.XTarget())>2 or Named.isNamed(TLO.Me.XTarget(1)) then
            if num(r:read(s, 'healpoint'))~=90 then
                r:set(s, 'healpoint', '90')
                r:set(s, 'grouphealpoint', '75')
                r:set(s, 'bighealpoint', '60')
            end
        elseif num(TLO.Me.XTarget(1).Level())>=num(TLO.Me.Level()) then
            if num(r:read(s, 'healpoint'))~=85 then
                r:set(s, 'healpoint', '85')
                r:set(s, 'grouphealpoint', '75')
                r:set(s, 'bighealpoint', '60')
            end
        elseif num(TLO.Me.XTarget(1).Level())>=num(TLO.Me.Level())-5 then
            if num(r:read(s, 'healpoint'))~=80 then
                r:set(s, 'healpoint', '80')
                r:set(s, 'grouphealpoint', '75')
                r:set(s, 'bighealpoint', '60')
            end
        else
            if num(r:read(s, 'healpoint'))~=70 then
                r:set(s, 'healpoint', '70')
                r:set(s, 'grouphealpoint', '75')
                r:set(s, 'bighealpoint', '60')
            end
        end
    elseif num(r:read(s, 'healpoint'))~=num(r:read(s, 'tbmhealpoint')) and not on(TLO.Raid.Members()) then
        r:set(s, 'healpoint', text(r:read(s, 'tbmhealpoint')))
        r:set(s, 'grouphealpoint', num(r:read(s, 'tbmhealpoint'))-5)
        r:set(s, 'bighealpoint', num(r:read(s, 'tbmhealpoint'))-10)
    elseif num(r:read(s, 'healpoint'))~=num(r:read(s, 'raidhealpoint')) and on(TLO.Raid.Members()) then
        r:set(s, 'healpoint', text(r:read(s, 'raidhealpoint')))
        r:set(s, 'grouphealpoint', num(r:read(s, 'raidhealpoint'))-5)
        r:set(s, 'bighealpoint', num(r:read(s, 'raidhealpoint'))-10)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Group HealQueue
    -- ----------------------------------------------------------------------------
end

function M.healqueue(r, ...)
    local s = r:frame({{'nextid', 'int'}}, ...)
    r:define(s, 'nexthealspell', 'string', 'local', 'NULL')
    r:define(s, 'groupmembertoheal', 'string', 'local', str(TLO.Spawn('ID '..text(r:read(s, 'nextid'))).Name()))
    -- ===Check to see if we can heal
    if not on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).ID()) then
        do return nil end
    end
    if num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).FeetWet())~=num(TLO.Me.FeetWet()) then
        do return nil end
    end
    if on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Hovering()) or on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Type.Equal('Corpse')()) then
        do return nil end
    end
    if on(TLO.Me.Buff('Withering Physicality XIII').ID()) and on(TLO.Me.Buff('Withering Faith XIII').ID()) and on(TLO.Me.AltAbilityReady(41)()) then
        r:call('aanow', '41', str(TLO.Me.ID()))
    end
    if on(TLO.Me.Buff('Withering Physicality XIII').ID()) and on(TLO.Me.Buff('Withering Faith XIII').ID()) and on(TLO.Me.AltAbilityReady(626)()) then
        r:call('aanow', '626', str(TLO.Me.ID()))
    end
    -- ====Cleric AAs before heals
    -- Self melee defenses are handled by the paced survival policy.
    -- Preventive AAs belong to Tank.priorityHeal's confirmed, paced policy.
    -- The legacy heal fallback must never interrupt a heal to retry them.
    -- =====Determine which heal to use
    if on(TLO.Me.SpellReady(text(r:read(s, 'patchheal2')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'patchheal2point'))) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())>=1) and num(TLO.Me.XTarget())>=1 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'patchheal2'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'patchheal2')))
    elseif on(TLO.Me.AltAbilityReady('Burst of Life')()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'clickhealpoint'))) and num(r:read(s, 'clickhealtimer'))==0 and num(TLO.Me.XTarget())>=1 then
        r:set(s, 'ClickHealTimer', '20')
        r:call('aanow', '7689', text(r:read(s, 'nextid')))
    elseif (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'clickhealpoint'))) and on(TLO.Me.AltAbilityReady('Divine Arbitration')()) and num(r:read(s, 'clickhealtimer'))==0 and on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Type.NotEqual('Pet')()) and num(TLO.Me.XTarget())>=1 then
        r:set(s, 'ClickHealTimer', '20')
        r:call('aanow', '169')
        if on(TLO.Me.AltAbilityReady(38)()) then
            Survival.activate(r,38,'group-recovery')
        end
    elseif on(TLO.FindItem(text(r:read(s, 'epicshield'))).ID()) and num(TLO.FindItem(text(r:read(s, 'epicshield'))).Timer())==0 and num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'clickhealpoint')) and num(r:read(s, 'clickhealtimer'))==0 and on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Type.NotEqual('Pet')()) and num(TLO.Me.XTarget())>=1 then
        r:set(s, 'ClickHealTimer', '20')
        r:call('itemnow', text(r:read(s, 'epicshield')))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'patchheal')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'patchhealpoint'))) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())>=1) and num(TLO.Me.XTarget())>=1 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'patchheal'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'patchheal')))
    elseif not (num(r:read(s, 'nextid'))==r:get(s,'tankid') and Tank.hardEncounter(r)) and (on(TLO.Me.SpellReady(text(r:read(s, 'wardspell')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'bighealpoint'))) and on(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Type.NotEqual('Pet')()) and num(TLO.Me.XTarget())>=1 and not on(TLO.Target.Buff(text(r:read(s, 'wardspell'))).ID()) and num(r:read(s, 'hottimer'))==0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'wardspell'))).Mana())) then
        r:set(s, 'nexthealspell', text(r:read(s, 'wardspell')))
        r:set(s, 'hottimer', num(TLO.Spell(text(r:read(s, 'wardspell'))).Duration.TotalSeconds())*num(r:read(s, 'durationmod'))*10)
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'bigheal1')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'bighealpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'bigheal1'))).Mana()) and num(r:read(s, 'nocures'))~=1 then
        r:set(s, 'nexthealspell', text(r:read(s, 'bigheal1')))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'bigheal2')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'bighealpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'bigheal2'))).Mana()) and num(r:read(s, 'nocures'))~=1 then
        r:set(s, 'nexthealspell', text(r:read(s, 'bigheal2')))
    elseif (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and on(TLO.Me.SpellReady(text(r:read(s, 'healnuke1')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(r:read(s, 'nextid'))==num(r:read(s, 'tankid'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'healnuke1'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'healnuke1')))
    elseif (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and on(TLO.Me.SpellReady(text(r:read(s, 'healnuke2')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(r:read(s, 'nextid'))==num(r:read(s, 'tankid'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'healnuke2'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'healnuke2')))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'nukeheal1')))()) and (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'nukeheal1'))).Mana()) then
        r:call('spellqueue', text(r:read(s, 'nukeheal1')), str(TLO.Me.XTarget(1).ID()))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'nukeheal2')))()) and (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'nukeheal2'))).Mana()) then
        r:call('spellqueue', text(r:read(s, 'nukeheal2')), str(TLO.Me.XTarget(1).ID()))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'remedyheal1')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and not eqi(text(r:read(s, 'remedyheal1')), 'Complete Heal') and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'remedyheal1'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'remedyheal1')))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'remedyheal1')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and eqi(text(r:read(s, 'remedyheal1')), 'Complete Heal') and num(TLO.Select(str(TLO.Spawn('id '..text(r:read(s, 'nextid'))).Class.ShortName())..',WAR,SHD,PAL')())>0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'remedyheal1'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'remedyheal1')))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'remedyheal2')))()) and (num(TLO.Spawn('id '..text(r:read(s, 'nextid'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'remedyheal2'))).Mana()) then
        r:set(s, 'nexthealspell', text(r:read(s, 'remedyheal2')))
    end
    if not eqi(text(r:read(s, 'nexthealspell')), 'NULL') then
        -- ------------Broadcast Spell--------------------
        if on(TLO.Me.Sitting()) then
            r:command(s, '/stand')
        end
        if on(TLO.Window('SpellBookWnd').Open()) then
            r:command(s, '/book')
        end
        if num(TLO.Target.ID())~=num(r:read(s, 'nextid')) then
            if on(TLO.Me.Combat()) then
                r:command(s, '/squelch /attack off')
            end
            r:command(s, '/target id '..text(r:read(s, 'nextid')))
            r:wait(500, function() return num(TLO.Target.ID())==num(r:read(s, 'nextid')) end)
        end
        if num(TLO.Target.ID())~=num(r:read(s, 'nextid')) then
            do return nil end
        end
        r:call('autocastmemorized', text(r:read(s, 'nexthealspell')))
        if on(TLO.Macro.Return.Equal('CAST_SUCCESS')()) and on(r:read(s, 'acverbose')) then
            r:call('autonotify', text(r:read(s, 'nexthealspell'))..' => '..text(r:read(s, 'groupmembertoheal')))
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: BuffGroup
    -- ----------------------------------------------------------------------------
end

function M.buffgroup(r, ...)
    if Tank.healingLock(r) then return end
    local s = r:frame({}, ...)
    r:define(s, 'bmember', 'int', 'local', '0')
    if num(r:read(s, 'groupbufftimer'))==0 then
        r:set(s, 'groupbufftimer', '1m')
    end
    for _i1 = 0, num(TLO.Group()) do
        r:set(s, 'bmember', _i1)
        if num(TLO.Group.Member(text(r:read(s, 'bmember'))).Distance())<100 then
            r:command(s, '/target id '..str(TLO.Group.Member(text(r:read(s, 'bmember'))).ID()))
            r:wait(500, function() return num(TLO.Target.ID())==num(TLO.Group.Member(text(r:read(s, 'bmember'))).ID()) end)
            r:wait(500, function() return num(TLO.Target.BuffsPopulated())==1 end)
            local id=num(TLO.Group.Member(text(r:read(s, 'bmember'))).ID())
            local spell=r:get({},'GroupBuff')
            if num(TLO.Target.ID())==id and Buffs.canRetry(r,spell,id) and Buffs.needed(spell,id) then
                r:set(s, 'GroupBuffRecast', '1')
                r.groupBuffTarget=id
                break
            end
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: HealXT
    -- ----------------------------------------------------------------------------
end

function M.healxt(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'emember', 'int', 'local', '0')
    r:define(s, 'worsthurtid', 'int', 'local', '0')
    r:define(s, 'worsthp', 'int', 'local', '100')
    r:define(s, 'worsthurtname', 'string', 'local', 'NULL')
    r:define(s, 'nexthealspell', 'string', 'local', 'NULL')
    for _i2 = 1, 10 do
        r:set(s, 'emember', _i2)
        if on(TLO.Me.XTarget(text(r:read(s, 'emember'))).Type.Equal('PC')()) and not on(TLO.Me.XTarget(text(r:read(s, 'emember'))).Hovering()) and on(TLO.Me.XTarget(text(r:read(s, 'emember'))).Type.NotEqual('Corpse')()) then
            if num(TLO.Me.XTarget(text(r:read(s, 'emember'))).Distance())<=200 and num(TLO.Me.XTarget(text(r:read(s, 'emember'))).PctHPs())<=num(r:read(s, 'worsthp')) and num(TLO.Me.XTarget(text(r:read(s, 'emember'))).PctHPs())>=1 then
                r:set(s, 'worsthurtid', str(TLO.Me.XTarget(text(r:read(s, 'emember'))).ID()))
                r:set(s, 'worsthurtname', str(TLO.Me.XTarget(text(r:read(s, 'emember'))).Name()))
                r:set(s, 'worsthp', str(TLO.Me.XTarget(text(r:read(s, 'emember'))).PctHPs()))
            end
        end
    end
    if num(r:read(s, 'worsthurtid'))>0 and num(r:read(s, 'worsthp'))<=num(r:read(s, 'grouphealpoint')) then
        if on(TLO.Me.SpellReady(text(r:read(s, 'patchheal2')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'patchheal2point'))) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())>=1) and num(TLO.Me.XTarget())>=1 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'patchheal2'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'patchheal2')))
        elseif on(TLO.Me.AltAbilityReady('Burst of Life')()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'clickhealpoint'))) and num(r:read(s, 'clickhealtimer'))==0 and num(TLO.Me.XTarget())>=1 then
            r:set(s, 'ClickHealTimer', '20')
            r:call('aanow', '7689', text(r:read(s, 'worsthurtid')))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'patchheal')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'patchhealpoint'))) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())>=1) and num(TLO.Me.XTarget())>=1 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'patchheal'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'patchheal')))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'wardspell')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'bighealpoint'))) and on(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).Type.NotEqual('Pet')()) and num(TLO.Me.XTarget())>=1 and not on(TLO.Target.Buff(text(r:read(s, 'wardspell'))).ID()) and num(r:read(s, 'hottimer'))==0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'wardspell'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'wardspell')))
            r:set(s, 'hottimer', num(TLO.Spell(text(r:read(s, 'wardspell'))).Duration.TotalSeconds())*num(r:read(s, 'durationmod'))*10)
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'bigheal1')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'bighealpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'bigheal1'))).Mana()) and num(r:read(s, 'nocures'))~=1 then
            r:set(s, 'nexthealspell', text(r:read(s, 'bigheal1')))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'bigheal2')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'bighealpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'bigheal2'))).Mana()) and num(r:read(s, 'nocures'))~=1 then
            r:set(s, 'nexthealspell', text(r:read(s, 'bigheal2')))
        elseif (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and on(TLO.Me.SpellReady(text(r:read(s, 'healnuke1')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(r:read(s, 'worsthurtid'))==num(r:read(s, 'tankid'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'healnuke1'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'healnuke1')))
        elseif (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and on(TLO.Me.SpellReady(text(r:read(s, 'healnuke2')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(r:read(s, 'worsthurtid'))==num(r:read(s, 'tankid'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'healnuke2'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'healnuke2')))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'nukeheal1')))()) and (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'nukeheal1'))).Mana()) then
            r:call('spellqueue', text(r:read(s, 'nukeheal1')), str(TLO.Me.XTarget(1).ID()))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'nukeheal2')))()) and (num(TLO.Spawn('NPC los '..str(TLO.Me.XTarget(1).Name())).Distance())<150) and (num(TLO.Me.XTarget(1).PctHPs())<90) and (num(TLO.Me.XTarget(1).PctHPs())>10) and num(TLO.Me.PctAggro())<50 and (num(TLO.Me.PctMana())>=num(r:read(s, 'manatonuke'))) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'nukeheal2'))).Mana()) then
            r:call('spellqueue', text(r:read(s, 'nukeheal2')), str(TLO.Me.XTarget(1).ID()))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'remedyheal1')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and not eqi(text(r:read(s, 'remedyheal1')), 'Complete Heal') and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'remedyheal1'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'remedyheal1')))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'remedyheal1')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and eqi(text(r:read(s, 'remedyheal1')), 'Complete Heal') and num(TLO.Select(str(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).Class.ShortName())..',WAR,SHD,PAL')())>0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'remedyheal1'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'remedyheal1')))
        elseif on(TLO.Me.SpellReady(text(r:read(s, 'remedyheal2')))()) and (num(TLO.Me.XTarget(text(r:read(s, 'worsthurtname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'remedyheal2'))).Mana()) then
            r:set(s, 'nexthealspell', text(r:read(s, 'remedyheal2')))
        end
        if not eqi(text(r:read(s, 'nexthealspell')), 'NULL') then
            r:call('spellqueue', text(r:read(s, 'nexthealspell')), text(r:read(s, 'worsthurtid')))
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: HealGroup
    -- ----------------------------------------------------------------------------
end

function M.healgroup(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'petworsthurtid', 'int', 'local', '0')
    r:define(s, 'petworsthp', 'int', 'local', '100')
    r:define(s, 'petworstname', 'string', 'local', 'NULL')
    r:define(s, 'worsthp', 'int', 'local', '100')
    r:define(s, 'worsthurtid', 'int', 'local', '0')
    r:define(s, 'worsthurtname', 'string', 'local', 'NULL')
    r:define(s, 'gmember', 'int', 'local', '0')
    r:define(s, 'HurtMember', 'int', 'local', '0')
    for _i3 = 0, num(TLO.Group()) do
        r:set(s, 'gmember', _i3)
        if num(TLO.Group.Member(text(r:read(s, 'gmember'))).ID())==num(r:read(s, 'qmtarget')) and num(TLO.Me.PctMana())>60 and num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctMana())<50 and on(TLO.Me.AltAbilityReady('Quiet Miracle')()) and on(TLO.Group()) and (not on(TLO.Group.Member(text(r:read(s, 'gmember'))).Hovering()) or on(TLO.Group.Member(text(r:read(s, 'gmember'))).Type.NotEqual('Corpse')())) then
            r:call('aanow', '135', str(TLO.Group.Member(text(r:read(s, 'gmember'))).ID()))
        end
        if num(TLO.Group.Member(text(r:read(s, 'gmember'))).Distance())<=num(r:read(s, 'healspellrange')) and num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs())<100 and not on(TLO.Group.Member(text(r:read(s, 'gmember'))).Hovering()) and on(TLO.Group.Member(text(r:read(s, 'gmember'))).Type.NotEqual('Corpse')()) and (num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs())>=1) then
            if (num(TLO.Group.Member(text(r:read(s, 'gmember'))).Distance())<100) and (num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs())<num(r:read(s, 'grouphealpoint'))) and (num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs())>=1) then
                r:set(s, 'HurtMember', num(r:read(s, 'hurtmember'))+1)
            end
            if num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs())<=num(r:read(s, 'worsthp')) and ((num(TLO.Me.XTarget(1).PctHPs())<=99) or num(TLO.Group.Member(text(r:read(s, 'gmember'))).Distance())<50) and (num(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs())>=1) then
                r:set(s, 'worsthurtid', str(TLO.Group.Member(text(r:read(s, 'gmember'))).ID()))
                r:set(s, 'worsthurtname', str(TLO.Group.Member(text(r:read(s, 'gmember'))).Name()))
                r:set(s, 'worsthp', str(TLO.Group.Member(text(r:read(s, 'gmember'))).PctHPs()))
            end
        end
        if on(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.ID()) then
            if num(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.Distance())<=num(r:read(s, 'healspellrange')) and (num(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.PctHPs())<=num(r:read(s, 'worsthp'))) and (num(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.PctHPs())<=num(r:read(s, 'pethealpoint'))) and num(r:read(s, 'pethealpoint'))>0 and (num(r:read(s, 'petworsthp'))>num(r:read(s, 'grouphealpoint'))) and (num(r:read(s, 'worsthp'))>num(r:read(s, 'grouphealpoint'))) then
                r:set(s, 'petworsthurtid', str(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.ID()))
                r:set(s, 'petworsthurtname', str(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.Name()))
                r:set(s, 'petworsthp', str(TLO.Group.Member(text(r:read(s, 'gmember'))).Pet.PctHPs()))
            end
        end
    end
    -- =============Main Tank Buff Check
    if num(TLO.Target.ID())==num(r:read(s, 'tankid')) and num(TLO.Target.BuffsPopulated())==1 then
        local divineNeeded=Buffs.needed(r:get(s,'DivineBuff'),r:get(s,'tankid'))
        if divineNeeded and num(r:read(s, 'divinebuffrecast'))~=1 then
            r:set(s, 'DivineBuffRecast', '1')
            r:set(s, 'bufftimer', '10s')
        end
        if not on(TLO.Spell(str(TLO.Target.Buff(text(r:read(s, 'tankbuffmatch')))())).ID()) and num(r:read(s, 'tankbuffrecast'))~=1 then
            r:set(s, 'TankBuffRecast', '1')
            r:set(s, 'bufftimer', '10s')
        end
        -- A missing or stale cached Promised buff must not reset its cooldown.
        if r:get({},'GroupBuffRecast')~=1 and Buffs.canRetry(r,r:get({},'GroupBuff'),r:get({},'tankid')) and
            Buffs.needed(r:get({},'GroupBuff'),r:get({},'tankid')) then
            r:set(s, 'GroupBuffRecast', '1')
            r.groupBuffTarget=r:get({},'tankid')
            r:set(s, 'bufftimer', '10s')
        end
        if not divineNeeded and num(r:read(s, 'divinebuffrecast'))~=0 then
            r:set(s, 'DivineBuffRecast', '0')
        end
        if on(TLO.Spell(str(TLO.Target.Buff(text(r:read(s, 'tankbuffmatch')))())).ID()) and num(r:read(s, 'tankbuffrecast'))~=0 then
            r:set(s, 'TankBuffRecast', '0')
        end
        -- Do not clear a pending group buff just because the tank is already
        -- covered; another member may be the intended recipient.
    end
    -- ============Group Healing
    if num(r:read(s, 'hurtmember'))>=2 and on(TLO.Me.AltAbilityReady(137)()) and on(TLO.Group()) then
        r:call('aanow', '137', str(TLO.Me.ID()))
    elseif num(r:read(s, 'hurtmember'))>=2 and on(TLO.Me.SpellReady(text(r:read(s, 'groupfastheal')))()) then
        r:call('spellqueue', text(r:read(s, 'groupfastheal')), str(TLO.Me.ID()))
    elseif num(r:read(s, 'hurtmember'))>=2 and on(TLO.Me.SpellReady(text(r:read(s, 'groupheal')))()) and num(r:read(s, 'nocures'))~=1 then
        r:call('spellqueue', text(r:read(s, 'groupheal')), str(TLO.Me.ID()))
    elseif num(TLO.Me.PctHPs())<=num(r:read(s, 'grouphealpoint')) then
        r:call('healqueue', str(TLO.Me.ID()))
    elseif (num(TLO.Group.Member(text(r:read(s, 'tankname'))).Distance())<=num(r:read(s, 'healspellrange'))) and (num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())<=num(r:read(s, 'healpoint'))) and num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())>=1 then
        r:call('healqueue', text(r:read(s, 'tankid')))
    elseif (num(TLO.Group.Member(text(r:read(s, 'worsthurtname'))).Distance())<=num(r:read(s, 'healspellrange'))) and num(r:read(s, 'worsthp'))<=num(r:read(s, 'grouphealpoint')) and num(TLO.Group.Member(text(r:read(s, 'worsthurtname'))).PctHPs())>=1 then
        r:call('healqueue', text(r:read(s, 'worsthurtid')))
    elseif (num(TLO.Spawn('id '..text(r:read(s, 'petworsthurtid'))).Distance())<=num(r:read(s, 'healspellrange'))) and num(r:read(s, 'petworsthp'))<=num(r:read(s, 'grouphealpoint')) and num(TLO.Spawn('id '..text(r:read(s, 'petworsthurtid'))).PctHPs())>=1 then
        r:call('healqueue', text(r:read(s, 'petworsthurtid')))
    elseif (on(TLO.Me.Poisoned.ID()) or on(TLO.Me.Diseased.ID())) and num(r:read(s, 'nocures'))~=1 and (on(TLO.Me.AltAbilityReady(153)()) or on(TLO.Me.AltAbilityReady(41)()) or on(TLO.Me.AltAbilityReady(1062)())) and num(r:read(s, 'curetimer'))==0 and not on(TLO.Me.Casting.ID()) then
        r:call('groupcure', str(TLO.Me.ID()))
    elseif on(TLO.Target.Type.Equal('PC')()) and num(TLO.Target.BuffsPopulated())==1 and num(r:read(s, 'nocures'))~=1 and (on(TLO.Target.Poisoned.ID()) or on(TLO.Target.Diseased.ID())) and (on(TLO.Me.AltAbilityReady(153)()) or on(TLO.Me.AltAbilityReady(41)()) or on(TLO.Me.AltAbilityReady(1062)())) and num(r:read(s, 'curetimer'))==0 and not on(TLO.Me.Casting.ID()) then
        r:call('groupcure', str(TLO.Target.ID()))
    elseif on(TLO.Target.Buff('Gift of Living Death').ID()) and num(r:read(s, 'curetimer'))==0 and not on(TLO.Me.Casting.ID()) then
        r:call('singlecure', str(TLO.Target.ID()))
    elseif num(r:read(s, 'usepromheals'))==1 and num(r:read(s, 'promisedtimer'))==0 and on(TLO.Me.XTarget(1).ID()) and num(r:read(s, 'tankid'))>0 and on(TLO.Spawn('id '..text(r:read(s, 'tankid'))).ID()) and not on(TLO.Spawn('id '..text(r:read(s, 'tankid'))).Hovering()) and num(TLO.Group.Member(text(r:read(s, 'tankname'))).Distance())<=num(r:read(s, 'promhealrange')) and num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())>num(r:read(s, 'healpoint')) and on(TLO.Me.Gem(text(r:read(s, 'promheal')))()) and on(TLO.Me.SpellReady(text(r:read(s, 'promheal')))()) and num(TLO.Me.CurrentMana())>=num(TLO.Spell(text(r:read(s, 'promheal'))).Mana()) then
        r:call('promisedheal')
    elseif (num(r:read(s, 'divinebuffon'))==1) and (num(r:read(s, 'divinebuffrecast'))==1) and (not on(TLO.Me.Casting.ID())) and (num(TLO.Spell(text(r:read(s, 'divinebuff'))).Range())>num(TLO.Group.Member(text(r:read(s, 'tankname'))).Distance())) and (num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())>=1) and (not on(TLO.Group.Member(text(r:read(s, 'tankname'))).Hovering())) and (num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())>num(r:read(s, 'healpoint'))) and num(r:read(s, 'bufftimer'))==0 then
        r:call('divineusage')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: PromisedHeal - authoritative timer, never reset from the buff cache
    -- ----------------------------------------------------------------------------
end

function M.promisedheal(r, ...)
    if Tank.healingLock(r) then return end
    local s = r:frame({}, ...)
    r:define(s, 'result', 'string', 'local', 'CAST_UNKNOWN')
    r:define(s, 'buffSource', 'string', 'local', 'cache')
    r:define(s, 'remaining', 'int', 'local', '0')
    if num(r:read(s, 'promisedtimer'))~=0 then
        do return nil end
    end
    -- Query the tank's own buff window only when a new attempt is due.
    -- A received NULL means the buff is absent; no response means unknown.
    if num(r:read(s, 'tankid'))==num(TLO.Me.ID()) then
        r:set(s, 'buffSource', 'self')
        r:set(s, 'remaining', str(TLO.Me.BuffDuration(text(r:read(s, 'promheal'))).Raw()))
    else
        local value=r:queryBuff(r:get(s,'tankname'),r:get(s,'promheal'),1000)
        if value~=nil then
            r:set(s,'remaining',tonumber(value) or 0)
            r:set(s,'buffSource','Actors')
        end
    end
    -- Use the cache only if a fresh direct response was unavailable.
    if eqi(text(r:read(s, 'buffsource')), 'cache') then
        if on(TLO.Spawn('id '..text(r:read(s, 'tankid'))).CachedBuff(text(r:read(s, 'promheal'))).SpellID()) then
            r:set(s, 'remaining', str(TLO.Spawn('id '..text(r:read(s, 'tankid'))).CachedBuff(text(r:read(s, 'promheal'))).Duration.Raw()))
        end
    end
    if num(r:read(s, 'remaining'))>0 then
        r:set(s, 'PromisedTimer', '5s')
        if num(r:read(s, 'remaining'))>3000 then
            r:set(s, 'PromisedTimer', (num(r:read(s, 'remaining'))/100)+20)
        end
        r:command(s, '/mqlog PromisedHeal spell='..text(r:read(s, 'promheal'))..' tank='..text(r:read(s, 'tankname'))..' source='..text(r:read(s, 'buffsource'))..' remaining_ms='..text(r:read(s, 'remaining'))..' action=defer cooldown_ticks='..text(r:read(s, 'promisedtimer')))
        do return nil end
    end
    -- A direct heal may have become urgent while waiting for the peer.
    if not on(TLO.Spawn('id '..text(r:read(s, 'tankid'))).ID()) or on(TLO.Spawn('id '..text(r:read(s, 'tankid'))).Hovering()) or num(TLO.Spawn('id '..text(r:read(s, 'tankid'))).PctHPs())<=num(r:read(s, 'healpoint')) or not on(TLO.Me.XTarget(1).ID()) or not on(TLO.Me.SpellReady(text(r:read(s, 'promheal')))()) then
        r:set(s, 'PromisedTimer', '5s')
        do return nil end
    end
    -- The cooldown remains authoritative even if the network/cache cannot confirm.
    r:set(s, 'PromisedTimer', '5s')
    r:call('spellqueue', text(r:read(s, 'promheal')), text(r:read(s, 'tankid')))
    r:set(s, 'result', r.last)
    if eqi(text(r:read(s, 'result')), 'CAST_SUCCESS') or eqi(text(r:read(s, 'result')), 'CAST_TAKEHOLD') then
        r:set(s, 'PromisedTimer', '25s')
        if num(TLO.Spell(text(r:read(s, 'promheal'))).MyDuration.TotalSeconds())>23 then
            r:set(s, 'PromisedTimer', (num(TLO.Spell(text(r:read(s, 'promheal'))).MyDuration.TotalSeconds())+2)*10)
        end
    else
        r:set(s, 'PromisedTimer', '5s')
    end
    r:command(s, '/mqlog PromisedHeal spell='..text(r:read(s, 'promheal'))..' tank='..text(r:read(s, 'tankname'))..' source='..text(r:read(s, 'buffsource'))..' result='..text(r:read(s, 'result'))..' cooldown_ticks='..text(r:read(s, 'promisedtimer')))
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: MedTime
    -- ----------------------------------------------------------------------------
end

function M.medtime(r, ...)
    if Tank.healingLock(r) then return end
    local s = r:frame({}, ...)
    r:command(s, '/doevents')
    if on(TLO.Me.AltAbilityReady('Veturika\'s Perseverance')()) and num(TLO.Me.PctMana())<=60 and num(TLO.Select(str(TLO.Zone.ID())..',344,345,202')())==0 and Melee.inCombat() then
        Survival.activate(r,798,'mana-recovery')
    elseif on(TLO.Me.AltAbilityReady('Quiet Miracle')()) and num(TLO.Me.PctMana())<=55 and num(TLO.Select(str(TLO.Zone.ID())..',344,345,202')())==0 and Melee.inCombat() then
        r:call('aanow', '135', str(TLO.Me.ID()))
    end
    if on(TLO.FindItem('Transvergence').ID()) and num(TLO.FindItem('Transvergence').Timer())==0 and num(TLO.Me.PctMana())<=50 and Melee.inCombat() then
        r:command(s, '/useitem "'..str(TLO.FindItem('Transvergence')())..'"')
    end
    if on(TLO.FindItem('Modulation').ID()) and num(TLO.FindItem('Modulation').Timer())==0 and num(TLO.Me.PctMana())<=50 and Melee.inCombat() then
        r:command(s, '/useitem "'..str(TLO.FindItem('Modulation')())..'"')
    end
    -- ---SIT Check
    if r:get({},'UseMelee')==1 and Melee.inCombat() then
        r:set({},'enablesit',0)
        return -- combat Yaulp belongs after healing; never sit on a sparse XTarget list
    end
    if (on(TLO.Me.Moving()) or Melee.inCombat() or on(TLO.MoveTo.Moving()) or on(TLO.Me.CombatState.Equal('COMBAT')()) or on(TLO.Stick.Status.Equal('ON')()) or on(TLO.AdvPath.Following())) and (num(r:read(s, 'enablesit'))==1) then
        r:set(s, 'enablesit', '0')
    end
    -- --Out of Combat MedTime - Sitting
    if on(TLO.Me.Standing()) and not on(TLO.Me.Moving()) and on(TLO.Stick.Status.Equal('OFF')()) and not Melee.inCombat() and not on(TLO.MoveTo.Moving()) and not on(TLO.AdvPath.Following()) and on(TLO.Me.CombatState.NotEqual('COMBAT')()) and on(TLO.Me.CombatState.NotEqual('DEBUFFED')()) and num(r:read(s, 'enablesit'))==0 and (num(TLO.Me.PctMana())<=80 and num(TLO.Me.MaxMana())>1000 or num(TLO.Me.PctEndurance())<=80) then
        r:set(s, 'enablesit', '1')
    elseif num(r:read(s, 'sittimer'))==0 and num(r:read(s, 'enablesit'))==0 and on(TLO.Me.Sitting()) and (on(TLO.Me.Moving()) or Melee.inCombat() or on(TLO.MoveTo.Moving()) or on(TLO.Me.CombatState.Equal('COMBAT')()) or on(TLO.Stick.Status.Equal('ON')()) or on(TLO.AdvPath.Following())) then
        r:command(s, '/stand')
        r:set(s, 'sittimer', '10s')
    elseif num(r:read(s, 'sittimer'))==0 and num(r:read(s, 'enablesit'))==1 and not on(TLO.Me.Sitting()) then
        r:command(s, '/sit')
        r:set(s, 'sittimer', '10s')
    end
    if num(r:read(s, 'enablesit'))==0 and not on(TLO.Me.Mount.ID()) and on(TLO.Zone.Outdoor()) and on(TLO.FindItem(text(r:read(s, 'mountitem'))).ID()) and not Melee.inCombat() and not on(TLO.MoveTo.Moving()) and not on(TLO.AdvPath.Following()) and on(TLO.Stick.Status.Equal('OFF')()) and not on(TLO.Me.FeetWet()) and not on(TLO.Me.Invis()) and num(r:read(s, 'usemelee'))~=1 then
        r:call('itemnow', text(r:read(s, 'mountitem')))
    elseif num(r:read(s, 'usemelee'))~=1 and num(r:read(s, 'enablesit'))==0 and (Melee.inCombat() or on(TLO.Me.CombatState.Equal('DEBUFFED')())) and on(TLO.Me.AltAbilityReady(489)()) and (not on(TLO.Me.Mount.ID())) and (not on(TLO.Me.Buff(str(TLO.Me.AltAbility(489).Spell())).ID())) and on(TLO.Spell(str(TLO.Me.AltAbility(489).Spell())).Stacks()) then
        r:call('aanow', '489')
    elseif num(r:read(s, 'usemelee'))~=1 and num(r:read(s, 'enablesit'))==0 and (num(r:read(s, 'gomana'))==0) and (Melee.inCombat() or on(TLO.Me.CombatState.Equal('DEBUFFED')())) and (not on(TLO.Me.Mount.ID())) and on(TLO.Me.SpellReady(text(r:read(s, 'yaulpspell')))()) and (not on(TLO.Me.Buff(text(r:read(s, 'yaulpspell'))).ID())) and on(TLO.Spell(text(r:read(s, 'yaulpspell'))).Stacks()) then
        r:command(s, '/cast "'..text(r:read(s, 'yaulpspell'))..'"')
        r:wait(2000, function() return not on(TLO.Me.Casting.ID()) end)
    end
    do return nil end
    -- -------------------------------------------------------------------------------------
    -- SUB: Rez Check
    -- -------------------------------------------------------------------------------------
end

function M.rezcheck(r, ...)
    if Tank.healingLock(r) then return end
    local safe=Tank.safeRez(r)
    if r.rezPending then Tank.tryRezAA(r,not safe);return end
    if on(TLO.Me.Casting.ID()) then return end
    if not safe and not Tank.safeCombatRez(r) then return end
    if not safe and not on(TLO.Me.AltAbilityReady('Blessing of Resurrection')()) then return end
    local s = r:frame({}, ...)
    if num(TLO.Select(str(TLO.Zone.ID())..',344,345,202')())~=0 then return end
    r:define(s, 'RezID', 'int', 'local')
    if num(r:read(s, 'reztimer'))==0 and num(TLO.Alert(3).Size())>0 then
        r:command(s, '/alert clear 3')
    end
    if Tank.tryRezAA(r,not safe) then return end
    if not safe then return end
    -- -Will not rez in Guild lobby - Guild Hall - Plane of Knowledge
    if on(TLO.Spawn('pccorpse noalert 3 group radius 100 zradius 50').ID()) and (num(TLO.Select(str(TLO.Zone.ID())..',344,345,202')())==0) then
        r:set(s, 'RezID', str(TLO.Spawn('pccorpse noalert 3 group radius 100 zradius 50').ID()))
        r:command(s, '/target id '..text(r:read(s, 'rezid')))
        r:wait(500, function() return num(TLO.Target.ID())==num(r:read(s, 'rezid')) end)
        r:command(s, '/corpse')
        r:wait(500, function() return num(TLO.Target.Distance())<10 end)
        -- Recheck safety after the drag, which may have taken time. A
        -- learned but cooling-down AA must not block the 96% spell fallback.
        if not Tank.safeRez(r) or not (num(TLO.Target.ID())==num(r:read(s, 'rezid')) and on(TLO.Target.Type.Equal('Corpse')())) then return end
        if on(TLO.Me.AltAbilityReady('Blessing of Resurrection')()) then
            Tank.tryRezAA(r,false)
        elseif on(TLO.FindItem(text(r:read(s, 'epicwand'))).ID()) and (num(TLO.FindItem(text(r:read(s, 'epicwand'))).Timer())==0) then
            r:command(s, '/useitem "'..text(r:read(s, 'epicwand'))..'"')
            r:wait(10000, function() return num(TLO.FindItem(text(r:read(s, 'epicwand'))).Timer())~=0 end)
            if num(TLO.FindItem(text(r:read(s, 'epicwand'))).Timer())~=0 then
                r:command(s, '/alert add 3 id '..text(r:read(s, 'rezid')))
                r:set(s, 'reztimer', '30s')
            end
        elseif on(TLO.Me.Book('Reviviscence')()) and num(TLO.Me.CurrentMana())>num(TLO.Spell('Reviviscence').Mana()) then
            if r:call('spellqueue','Reviviscence',r:get(s,'RezID'))=='CAST_SUCCESS' then
                r:command(s, '/alert add 3 id '..text(r:read(s, 'rezid')))
                r:set(s, 'reztimer', '30s')
            end
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: BuffCheck
    -- ----------------------------------------------------------------------------
end

function M.buffcheck(r, ...)
    if Tank.healingLock(r) then return end
    local s = r:frame({}, ...)
    if num(r:read(s, 'buffrecasttimer'))~=0 then
        do return nil end
    end
    r:set(s, 'BuffRecastTimer', '3s')
    local me=num(TLO.Me.ID())
    local function needSelf(key)
        local spell=r:get({},key)
        if not Buffs.canRetry(r,spell,me) then return false end
        local needed,reason=Buffs.needed(spell,me)
        Buffs.logDecision(r,spell,me,reason)
        return needed
    end
    if (not on(TLO.Me.Casting.ID()) and num(r:read(s, 'usedruid'))==0 and on(TLO.Me.Book(text(r:read(s, 'selfbuff')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'selfbuff'))).Mana())) and needSelf('SelfBuff') then
        r:call('buffqueue', text(r:read(s, 'selfbuff')), str(TLO.Me.ID()))
    elseif (on(TLO.Me.Book(text(r:read(s, 'groupbuff')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'groupbuff'))).Mana())) and needSelf('GroupBuff') then
        r:call('buffqueue', text(r:read(s, 'groupbuff')), str(TLO.Me.ID()))
    elseif num(r:read(s, 'groupbuffrecast'))==1 and on(TLO.Me.Book(text(r:read(s, 'groupbuff')))()) and num(r:read(s, 'bufftimer'))==0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'groupbuff'))).Mana()) then
        r:call('buffqueue',r:get({},'GroupBuff'),r.groupBuffTarget or r:get({},'tankid'))
        r:set(s, 'GroupBuffRecast', '0')
        r.groupBuffTarget=nil
    elseif num(r:read(s, 'tankbuffrecast'))==1 and not on(TLO.Me.Casting.ID()) and num(TLO.Spell(text(r:read(s, 'tankbuff'))).Range())>num(TLO.Group.Member(text(r:read(s, 'tankname'))).Distance()) and not on(TLO.Spawn(text(r:read(s, 'tankname'))).Hovering()) and on(TLO.Me.Book(text(r:read(s, 'tankbuff')))()) and num(r:read(s, 'bufftimer'))==0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'tankbuff'))).Mana()) then
        r:call('buffqueue', text(r:read(s, 'tankbuff')), text(r:read(s, 'tankid')))
        r:set(s, 'TankBuffRecast', '0')
    elseif not on(TLO.Me.Casting.ID()) and num(TLO.Spell(text(r:read(s, 'symbolbuff'))).Range())>num(TLO.Spawn(text(r:read(s, 'symbolbuffrecast'))).Distance()) and on(TLO.Spawn(text(r:read(s, 'symbolbuffrecast'))).ID()) and not on(TLO.Spawn(text(r:read(s, 'symbolbuffrecast'))).Hovering()) and on(TLO.Me.Book(text(r:read(s, 'symbolbuff')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'symbolbuff'))).Mana()) and num(r:read(s, 'bufftimer'))==0 then
        r:call('buffqueue', text(r:read(s, 'symbolbuff')), str(TLO.Spawn(text(r:read(s, 'symbolbuffrecast'))).ID()))
        r:set(s, 'SymbolBuffRecast', '0')
    elseif not on(TLO.Me.Casting.ID()) and num(TLO.Spell(text(r:read(s, 'hpbuff'))).Range())>num(TLO.Spawn(text(r:read(s, 'hpbuffrecast'))).Distance()) and on(TLO.Spawn(text(r:read(s, 'hpbuffrecast'))).ID()) and not on(TLO.Spawn(text(r:read(s, 'hpbuffrecast'))).Hovering()) and on(TLO.Me.Book(text(r:read(s, 'hpbuff')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'hpbuff'))).Mana()) and num(r:read(s, 'bufftimer'))==0 then
        r:call('buffqueue', text(r:read(s, 'hpbuff')), str(TLO.Spawn(text(r:read(s, 'hpbuffrecast'))).ID()))
        r:set(s, 'HPBuffRecast', '0')
    elseif not on(TLO.Me.Casting.ID()) and num(TLO.Spell(text(r:read(s, 'tankbuff'))).Range())>num(TLO.Spawn(text(r:read(s, 'shiningbuffrecast'))).Distance()) and on(TLO.Spawn(text(r:read(s, 'shiningbuffrecast'))).ID()) and not on(TLO.Spawn(text(r:read(s, 'shiningbuffrecast'))).Hovering()) and on(TLO.Me.Book(text(r:read(s, 'tankbuff')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'tankbuff'))).Mana()) and num(r:read(s, 'bufftimer'))==0 then
        r:call('buffqueue', text(r:read(s, 'tankbuff')), str(TLO.Spawn(text(r:read(s, 'shiningbuffrecast'))).ID()))
        r:set(s, 'ShiningBuffRecast', '0')
    elseif num(r:read(s, 'divinebuffon'))==1 and num(r:read(s, 'divinebuffrecast'))==1 and not on(TLO.Me.Casting.ID()) and num(TLO.Spell(text(r:read(s, 'divinebuff'))).Range())>num(TLO.Group.Member(text(r:read(s, 'tankname'))).Distance()) and num(TLO.Group.Member(text(r:read(s, 'tankname'))).PctHPs())>=1 and not on(TLO.Group.Member(text(r:read(s, 'tankname'))).Hovering()) and on(TLO.Me.Book(text(r:read(s, 'divinebuff')))()) and num(r:read(s, 'bufftimer'))==0 and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'divinebuff'))).Mana()) then
        r:call('divineusage')
    elseif (on(TLO.Bool(text(r:read(s, 'aurabuff1')))()) and (not on(TLO.Me.Casting.ID())) and not on(TLO.Me.Aura(1).Name.Find(text(r:read(s, 'cleanaura1')))()) and not on(TLO.Me.Aura(2).Name.Find(text(r:read(s, 'cleanaura1')))()) and on(TLO.Me.Book(text(r:read(s, 'aurabuff1')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'aurabuff1'))).Mana())) and needSelf('aurabuff1') then
        r:call('buffqueue', text(r:read(s, 'aurabuff1')), str(TLO.Me.ID()))
    elseif (on(TLO.Bool(text(r:read(s, 'aurabuff2')))()) and (not on(TLO.Me.Casting.ID())) and not on(TLO.Me.Aura(1).Name.Find(text(r:read(s, 'cleanaura2')))()) and not on(TLO.Me.Aura(2).Name.Find(text(r:read(s, 'cleanaura2')))()) and on(TLO.Me.Book(text(r:read(s, 'aurabuff2')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'aurabuff2'))).Mana())) and needSelf('aurabuff2') then
        r:call('buffqueue', text(r:read(s, 'aurabuff2')), str(TLO.Me.ID()))
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DA Logic
    -- ----------------------------------------------------------------------------
end

function M.dalogic(r, ...)
    local s = r:frame({}, ...)
    if Cast.busy() then return end
    if on(TLO.Me.Song('"Touch of the Divine"').ID()) then
        r:command(s, '/echo Touch of the Divine detected!')
        r:command(s, '/removebuff Touch of the Divine')
        r:wait(500, function() return not on(TLO.Me.Song('"Touch of the Divine"').ID()) end)
    end
    if on(TLO.Me.AltAbilityReady('Divine Peace')()) and num(TLO.Me.PctMana())>=8 then
        Survival.activate(r,464,'aggro-escape')
    elseif on(TLO.Me.AltAbilityReady('Sanctuary')()) then
        Survival.activate(r,396,'aggro-self-heal')
    elseif on(TLO.Me.AltAbilityReady('Silent Casting')()) then
        r:call('aanow', '494')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Aggro Check
    -- ----------------------------------------------------------------------------
end

function M.aggrocheck(r, ...)
    local s = r:frame({}, ...)
    if Cast.busy() then return end
    if on(TLO.Me.AltAbilityReady('Divine Peace')()) and num(TLO.Me.PctMana())>=8 then
        Survival.activate(r,464,'aggro-escape')
    elseif on(TLO.Me.AltAbilityReady('Sanctuary')()) then
        Survival.activate(r,396,'aggro-self-heal')
    elseif on(TLO.Me.AltAbilityReady('Silent Casting')()) then
        r:call('aanow', '494')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Misc Events
    -- ----------------------------------------------------------------------------
end

function M.event_gomana(r, ...)
    local s = r:frame({}, ...)
    r:set(s, 'GoMana', '1')
    r:command(s, '/timed 180 /varset GoMana 0')
    r:call('healgroup')
    do return nil end
end

function M.event_gomoff(r, ...)
    local s = r:frame({}, ...)
    r:set(s, 'GoMana', '0')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Symbol - HP Buff Single use
    -- ----------------------------------------------------------------------------
end

function M.event_chat(r, ...)
    local s = r:frame({{'ChatType', 'string'}, {'ChatSender', 'string'}, {'ChatText', 'string'}}, ...)
    if on(TLO.Spawn('pc '..text(r:read(s, 'chatsender'))).ID()) and eqi(text(r:read(s, 'chattype')), 'tell') then
        r:command(s, '/mqlog '..text(r:read(s, 'chatsender'))..' -- '..text(r:read(s, 'chattext')))
    end
    if on(TLO.Spawn(text(r:read(s, 'chatsender'))).ID()) then
        if on(TLO.Select(text(r:read(s, 'chattext'))..',symbol,Symbol,SYMBOL')()) and (num(TLO.Spawn(text(r:read(s, 'chatsender'))).Distance())<100) then
            r:set(s, 'SymbolBuffRecast', str(TLO.Spawn(text(r:read(s, 'chatsender'))).ID()))
        end
        if on(TLO.Select(text(r:read(s, 'chattext'))..',hpbuff,HPBuff,HPBUFF,HpBuff,Hpbuff,HPbuff')()) and (num(TLO.Spawn(text(r:read(s, 'chatsender'))).Distance())<100) then
            r:set(s, 'HPBuffRecast', str(TLO.Spawn(text(r:read(s, 'chatsender'))).ID()))
        end
        if on(TLO.Select(text(r:read(s, 'chattext'))..',Shining,shining')()) and (num(TLO.Spawn(text(r:read(s, 'chatsender'))).Distance())<100) then
            r:set(s, 'ShiningBuffRecast', str(TLO.Spawn(text(r:read(s, 'chatsender'))).ID()))
        end
        if on(TLO.Select(text(r:read(s, 'chattext'))..',Cure,cure,CURE')()) and (num(TLO.Spawn(text(r:read(s, 'chatsender'))).Distance())<200) then
            r:call('singlecure', str(TLO.Spawn(text(r:read(s, 'chatsender'))).ID()))
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SingleCure
    -- ----------------------------------------------------------------------------
end

function M.singlecure(r, ...)
    local s = r:frame({{'cureid', 'int'}}, ...)
    r:set(s, 'CureTimer', '10s')
    if on(TLO.Me.SpellReady(text(r:read(s, 'bigheal1')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'bigheal1'))).Mana()) then
        r:call('spellqueue', text(r:read(s, 'bigheal1')), text(r:read(s, 'cureid')))
    elseif on(TLO.Me.SpellReady(text(r:read(s, 'bigheal2')))()) and num(TLO.Me.CurrentMana())>num(TLO.Spell(text(r:read(s, 'bigheal2'))).Mana()) then
        r:call('spellqueue', text(r:read(s, 'bigheal2')), text(r:read(s, 'cureid')))
    elseif on(TLO.Me.AltAbilityReady(41)()) and not on(TLO.Me.Casting.ID()) then
        r:call('aanow', '41', text(r:read(s, 'cureid')))
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: GroupCure
    -- ----------------------------------------------------------------------------
end

function M.groupcure(r, ...)
    local s = r:frame({{'cureid', 'int'}}, ...)
    r:set(s, 'CureTimer', '10s')
    if on(TLO.Me.AltAbilityReady(153)()) then
        r:call('aanow', '153', text(r:read(s, 'cureid')))
    elseif on(TLO.Me.AltAbilityReady(1062)()) then
        r:call('aanow', '1062', text(r:read(s, 'cureid')))
    elseif on(TLO.Me.AltAbilityReady(41)()) and not on(TLO.Me.Casting.ID()) then
        r:call('aanow', '41', text(r:read(s, 'cureid')))
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DivineUsage
    -- ----------------------------------------------------------------------------
end

function M.divineusage(r, ...)
    local s = r:frame({}, ...)
    local spell,id=r:get(s,'DivineBuff'),tonumber(r:get(s,'tankid')) or 0
    local key=tostring(spell)..':'..id
    r.divineNext=r.divineNext or {}
    if r:get(s,'DivineBuffOn')~=1 or id<=0 or Cast.busy() or not Tank.protectionSafe(r) or
       mq.gettime()<(r.divineNext[key] or 0) or not Buffs.canRetry(r,spell,id) or
       not on(TLO.Me.Gem(spell)()) or not on(TLO.Me.SpellReady(spell)()) then return 'CAST_SKIPPED' end
    r:set(s, 'Emeralds', str(TLO.FindItem('=Emerald').StackCount()))
    r:set(s, 'Pearls', str(TLO.FindItem('=Pearl').StackCount()))
    if (num(r:read(s, 'emeralds'))<2 and not eqi(text(r:read(s, 'divinebuff')), 'Death Pact')) or (eqi(text(r:read(s, 'divinebuff')), 'Death Pact') and num(r:read(s, 'pearls'))<2) then
        r:command(s, '/echo Unable to cast '..text(r:read(s, 'divinebuff'))..' No reagent disabling Divine Casting')
        r:set(s, 'DivineBuffOn', '0')
        r:set(s, 'changetoini', '1')
    else
        -- Guard before attempting: a cache miss or failed cast must not retry
        -- every pass. Cooldowns belong to this spell and recipient.
        r.divineNext[key]=mq.gettime()+10000
        local result=r:call('buffqueue',spell,id)
        r.divineNext[key]=mq.gettime()+10000
        if result=='CAST_SUCCESS' or result=='CAST_TAKEHOLD' then
            r:set(s, 'DivineBuffRecast', '0')
            local timer=num(TLO.Me.GemTimer(spell).Raw())
            r.divineNext[key]=mq.gettime()+math.max(3000,timer)
        end
        r:log('Divine protection result='..tostring(result)..' spell='..spell..' target='..id)
        return result
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Buff Event
    -- ----------------------------------------------------------------------------
end

function M.event_buff(r, ...)
    local s = r:frame({{'line', 'string'}, {'Mybuff', 'string'}}, ...)
    if eqi(text(r:read(s, 'mybuff')), text(r:read(s, 'tankbuffmatch'))) then
        r:set(s, 'TankBuffRecast', '1')
    end
    if eqi(text(r:read(s, 'mybuff')), text(r:read(s, 'divinebuff'))) then
        r:set(s, 'DivineBuffRecast', '1')
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: TankChangeCheck
    -- ----------------------------------------------------------------------------
end

function M.tankchangecheck(r, ...)
    Tank.update(r, r:frame({}, ...))
end

return M
