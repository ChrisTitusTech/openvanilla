-- Generated from auto_WAR.mac; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local tlo = require('automacros.tlo')
local TLO, num, on, str, text, eqi, findi = tlo.TLO, tlo.num, tlo.on, tlo.str, tlo.text, tlo.eqi, tlo.findi
local War = require('automacros.warrior')
local Coord = require('automacros.coordination')
local Catalog = require('automacros.ability_catalog')
local Buffs = require('automacros.buffs')
local M = {}
M.events = {}
M.binds = {}
M.chat = {}
M.events[#M.events+1] = {'discreject', 'You cannot #*#'}
M.events[#M.events+1] = {'discreject', 'You can not #*#'}
M.events[#M.events+1] = {'discreject', 'You can only #*#'}
M.events[#M.events+1] = {'discreject', 'You must #*#'}
M.events[#M.events+1] = {'discreject', 'You do not have #*#'}
M.events[#M.events+1] = {'discreject', 'You do not seem to have ability #*#'}
M.events[#M.events+1] = {'discreject', 'You have not recovered #*#'}
M.events[#M.events+1] = {'discreject', 'You are not #*#'}
M.events[#M.events+1] = {'discreject', 'You are too #*#'}
M.events[#M.events+1] = {'discreject', 'Your discipline #*#'}
M.events[#M.events+1] = {'discreject', 'Your ability #*#'}

function M.main(r, ...)
    local s = r:frame({}, ...)
    r:command(s, '/doevents flush')
    r:call('autoversioncheck', '9')
    r:call('varsetup')
    r:call('classvarsetup')
    r:call('aliassetup')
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
    if Catalog.refresh(r,'war') then return end
    War.tick(r)
end
function M.onstop(r)
    Catalog.stopWarDefense(r)
    War.restoreFieldPlugin(r)
    Coord.publish(r,0)
    if r.killTLORegistered and type(require('mq').RemoveTopLevelObject)=='function' then
        require('mq').RemoveTopLevelObject('AutoLuaKillTarget')
        r.killTLORegistered=false
    end
end

function M.classvarsetup(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'classversion', 'string', 'outer', '"1.1.0 released 2-28-2018"')
    r:define(s, 'meleemit', 'string', 'outer', 'NULL')
    r:define(s, 'missall', 'string', 'outer', 'NULL')
    r:define(s, 'absorball', 'string', 'outer', 'NULL')
    r:define(s, 'parryall', 'string', 'outer', 'NULL')
    r:define(s, 'shieldhit', 'string', 'outer', 'NULL')
    r:define(s, 'groupac', 'string', 'outer', 'NULL')
    r:define(s, 'groupdodge', 'string', 'outer', 'NULL')
    r:define(s, 'defenseac', 'string', 'outer', 'NULL')
    r:define(s, 'bmdisc', 'string', 'outer', 'NULL')
    r:define(s, 'aeroar', 'string', 'outer', 'NULL')
    r:define(s, 'aeselfbuff', 'string', 'outer', 'NULL')
    r:define(s, 'aehealhate', 'string', 'outer', 'NULL')
    r:define(s, 'aehitall', 'string', 'outer', 'NULL')
    r:define(s, 'taunt1', 'string', 'outer', 'NULL')
    r:define(s, 'taunt2', 'string', 'outer', 'NULL')
    r:define(s, 'endregen', 'string', 'outer', 'NULL')
    r:define(s, 'waraura', 'string', 'outer', 'NULL')
    -- -Set WAR Variables
    r:define(s, 'stayontarget', 'int', 'outer', '0')
    r:call('loadini', 'General', 'UseMelee', 'int', '1')
    -- -Config Options
    r:call('loadini', 'General', 'FollowToonName', 'string', 'NULLNULLNULLNULLNULL')
    r:call('loadini', 'General', 'UseFellowship', 'int', '0')
    r:call('loadini', 'General', 'InstantRelease', 'int', '0')
    r:call('loadini', 'General', 'ReturnToCamp', 'int', '0')
    r:call('loadini', 'General', 'AutoCampRadius', 'int', '30')
    r:call('loadini', 'General', 'AutoAssistAt', 'int', '100')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: CheckAggro
    -- ----------------------------------------------------------------------------
end

function M.checkaggro(r, ...)
    local s = r:frame({}, ...)
    r:define(s, 'badaggro', 'int', 'local', '0')
    r:set(s, "badaggro", r.warriorBadAggro or 0)
    if War.mitigate(r) then return end
    local function defensive()
    -- Major defensive cooldowns are scheduled exclusively by War.mitigate.
    -- Never count neutral/bystander spawns as engaged mobs.
    if r.warriorHardEncounter and (not on(TLO.Me.Buff('Warlord\'s Tenacity').ID()) and on(TLO.Me.AltAbilityReady('Imperator\'s Command')())) and Buffs.aaAllowed(2011) then
        r:call('aanow', '2011')
    elseif (r.warriorHostileCount or 0)>=2 and (on(r:abilityReady(text(r:read(s, 'aehealhate')))) and not on(TLO.Me.Buff(text(r:read(s, 'aehealhate'))).ID()) and not on(TLO.Me.Buff(text(r:read(s, 'aeselfbuff'))).ID()) and num(TLO.Me.PctEndurance())>10) then
        r:call('discnow', text(r:read(s, 'aehealhate')))
    elseif (r.warriorHostileCount or 0)>=2 and (on(r:abilityReady(text(r:read(s, 'aeselfbuff')))) and not on(TLO.Me.Buff(text(r:read(s, 'aehealhate'))).ID()) and not on(TLO.Me.Buff(text(r:read(s, 'aeselfbuff'))).ID()) and num(TLO.Me.PctEndurance())>10) and Buffs.selfStacks(r:get(s,'aeselfbuff')) then
        r:call('discnow', text(r:read(s, 'aeselfbuff')))
    elseif (r.warriorHostileCount or 0)>=1 and (not on(TLO.Me.ActiveDisc.ID()) and on(r:abilityReady(text(r:read(s, 'defenseac'))))) then
        r:call('discqueue', text(r:read(s, 'defenseac')))
    end
    end
    local function aggro()
    -- Single-target pickup and threat are handled from confirmed XTargets
    -- before the melee range gate. Area abilities must not pull bystanders.
    if (r.warriorBadAggro or 0)>0 and on(r:abilityReady(text(r:read(s, 'aeroar')))) and War.safeAreaAggro(r) then
        r:call('discnow', text(r:read(s, 'aeroar')))
    elseif (r.warriorBadAggro or 0)>0 and on(TLO.Me.AltAbilityReady('Area Taunt')()) and War.safeAreaAggro(r) then
        r:call('aanow', '110')
    end
    end
    if num(TLO.Me.PctHPs())<30 then defensive(); aggro() else aggro(); defensive() end
    -- --Reaction Discs
    if on(r:abilityReady(text(r:read(s, 'shieldhit')))) and num(TLO.Me.PctHPs())<70 and num(TLO.Me.Endurance())>500 then
        r:call('discnow', text(r:read(s, 'shieldhit')))
    elseif on(TLO.Me.AltAbilityReady('Battle Leap')()) and not on(TLO.Me.Song('Battle Leap').ID()) and num(TLO.Target.Distance())<50 then
        r:call('aanow', '611')
    end
end

function M.downtimediscs(r, ...)
    local s = r:frame({}, ...)
    -- Out of Combat
    if (num(TLO.Me.PctEndurance())>20 and on(TLO.Group()) and not on(TLO.Me.Invis()) and not on(TLO.Me.Sitting()) and not on(TLO.Me.Combat()) and num(TLO.Me.XTarget())==0) and War.refreshField(r,r:get(s,'groupac')) then
        return
    end
    if (num(TLO.Me.PctEndurance())>20 and on(TLO.Group()) and on(r:abilityReady(text(r:read(s, 'groupdodge')))) and not on(TLO.Me.Invis()) and not on(TLO.Me.Sitting()) and not on(TLO.Me.Combat()) and num(TLO.Me.XTarget())==0 and not on(TLO.Me.Song('Commanding Voice').ID())) and Buffs.selfStacks(r:get(s,'groupdodge')) then
        r:call('discnow', text(r:read(s, 'groupdodge')))
    elseif num(TLO.Me.PctEndurance())<21 and num(TLO.Me.Endurance())>313 and on(r:abilityReady(text(r:read(s, 'endregen')))) and not on(TLO.Me.CombatState.Equal('combat')()) and not on(TLO.Me.Invis()) then
        r:call('discqueue', text(r:read(s, 'endregen')))
    elseif not on(TLO.Spell(str(TLO.Me.Aura(1)())).ID()) and not on(TLO.Me.Moving()) and not on(TLO.Me.Invis()) and on(TLO.Me.State.NotEqual('FEIGN')()) and on(TLO.Me.CombatAbility(str(TLO.Spell(text(r:read(s, 'waraura'))).RankName()))()) and num(TLO.Me.PctEndurance())>10 then
        r:call('discnow', text(r:read(s, 'waraura')))
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SetupSpells
    -- ----------------------------------------------------------------------------
end

function M.setupspells(r, ...)
    local s = r:frame({}, ...)
    -- --One off discs
    Catalog.select(r,'war','bmdisc')
    Catalog.select(r,'war','missall')
    Catalog.select(r,'war','absorball')
    Catalog.select(r,'war','parryall')
    Catalog.select(r,'war','aeselfbuff')
    Catalog.select(r,'war','aehealhate')
    Catalog.select(r,'war','groupdodge')
    -- ---Melee Mitigation Disc
    Catalog.select(r,'war','meleemit')
    -- ---Defense AC Disc
    Catalog.select(r,'war','defenseac')
    -- ---Group AC Disc
    Catalog.select(r,'war','groupac')
    -- ---Taunt1
    Catalog.select(r,'war','taunt1')
    -- ---AE Taunt
    Catalog.select(r,'war','aeroar')
    -- ---Taunt2
    Catalog.select(r,'war','taunt2')
    -- ---AE Hit all
    Catalog.select(r,'war','aehitall')
    -- --- Shield Hit and Block
    Catalog.select(r,'war','shieldhit')
    -- ---Fast Endurance regen
    Catalog.select(r,'war','endregen')
    -- ---Aura usage
    Catalog.select(r,'war','waraura')
    Catalog.complete(r,'war')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: INIChanges
    -- ----------------------------------------------------------------------------
end

function M.inichanges(r, ...)
    local s = r:frame({}, ...)
    r:set(s, 'changetoini', '0')
    r:call('setini', 'General', 'acverbose', 'int', text(r:read(s, 'acverbose')))
    r:call('setini', 'General', 'UseMelee', 'int', text(r:read(s, 'usemelee')))
    r:call('setini', 'General', 'FollowToonName', 'string', text(r:read(s, 'followtoonname')))
    r:call('setini', 'General', 'UseFellowship', 'int', text(r:read(s, 'usefellowship')))
    r:call('setini', 'General', 'InstantRelease', 'int', text(r:read(s, 'instantrelease')))
    r:call('setini', 'General', 'ReturnToCamp', 'int', text(r:read(s, 'returntocamp')))
    r:call('setini', 'General', 'AutoCampRadius', 'int', text(r:read(s, 'autocampradius')))
    do return nil end
end

function M.discqueue(r,spell) return War.discipline(r,spell,true) end
function M.discnow(r,spell) return War.discipline(r,spell,false) end
function M.aanow(r,id) return War.aa(r,id) end
function M.abilitynow(r,name) return War.ability(r,name) end

function M.event_discreject(r,line) return War.rejection(r,line) end

return M
