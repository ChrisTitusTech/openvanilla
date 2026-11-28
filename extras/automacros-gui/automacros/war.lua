-- Generated from auto_WAR.mac; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local War = require('automacros.warrior')
local Coord = require('automacros.coordination')
local Catalog = require('automacros.ability_catalog')
local Buffs = require('automacros.buffs')
local M = {}
M.events = {}
M.binds = {}
M.chat = {}
M.events[#M.events+1] = {[=[discreject]=], [=[You cannot #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You can not #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You can only #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You must #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You do not have #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You do not seem to have ability #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You have not recovered #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You are not #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[You are too #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[Your discipline #*#]=]}
M.events[#M.events+1] = {[=[discreject]=], [=[Your ability #*#]=]}

function M.main(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/doevents flush]=])
    r:invoke(s, [=[autoversioncheck]=], [=[9]=])
    r:invoke(s, [=[varsetup]=], [=[]=])
    r:invoke(s, [=[classvarsetup]=], [=[]=])
    r:invoke(s, [=[aliassetup]=], [=[]=])
    r:invoke(s, [=[setupspells]=], [=[]=])
    if r:condition(s, [=[${Cursor.ID}]=]) then
        r:command(s, [=[/autoinventory]=])
    end
    ::mainloop::
    if r:condition(s, [=[${Me.Zoning}]=]) then
        r:invoke(s, [=[zoning]=], [=[]=])
    end
    if r:condition(s, [=[${changetoini}==1]=]) then
        r:invoke(s, [=[inichanges]=], [=[]=])
    end
    if r:condition(s, [=[${Cursor.ID}]=]) then
        r:invoke(s, [=[bagmodrods]=], [=[]=])
    end
    r:command(s, [=[/doevents]=])
    r:invoke(s, [=[classmainloop]=], [=[]=])
    if r:condition(s, [=[${Me.Hovering}]=]) then
        r:invoke(s, [=[deathsub]=], [=[]=])
    end
    if r:condition(s, [=[${Spawn[${FollowToonName}].ID}&&!${MoveTo.Moving}]=]) then
        r:invoke(s, [=[followtoon]=], [=[]=])
    end
    if r:condition(s, [=[!${Me.XTarget[1].ID}]=]) then
        r:invoke(s, [=[autocampcheck]=], [=[]=])
    end
    r:delay(s, [=[1]=], [=[]=])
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
    end
end

function M.classvarsetup(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[classversion 	string outer "1.1.0 released 2-28-2018"]=])
    r:declare(s, [=[meleemit		string outer NULL]=])
    r:declare(s, [=[missall		string outer NULL]=])
    r:declare(s, [=[absorball		string outer NULL]=])
    r:declare(s, [=[parryall		string outer NULL]=])
    r:declare(s, [=[shieldhit		string outer NULL]=])
    r:declare(s, [=[groupac		string outer NULL]=])
    r:declare(s, [=[groupdodge		string outer NULL]=])
    r:declare(s, [=[defenseac		string outer NULL]=])
    r:declare(s, [=[bmdisc			string outer NULL]=])
    r:declare(s, [=[aeroar			string outer NULL]=])
    r:declare(s, [=[aeselfbuff		string outer NULL]=])
    r:declare(s, [=[aehealhate		string outer NULL]=])
    r:declare(s, [=[aehitall		string outer NULL]=])
    r:declare(s, [=[taunt1			string outer NULL]=])
    r:declare(s, [=[taunt2			string outer NULL]=])
    r:declare(s, [=[endregen		string outer NULL]=])
    r:declare(s, [=[waraura		string outer NULL]=])
    -- -Set WAR Variables
    r:declare(s, [=[stayontarget	int outer 0]=])
    r:invoke(s, [=[loadini]=], [=[General UseMelee int 1]=])
    -- -Config Options
    r:invoke(s, [=[loadini]=], [=[General FollowToonName string NULLNULLNULLNULLNULL]=])
    r:invoke(s, [=[loadini]=], [=[General UseFellowship 	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General InstantRelease 	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General ReturnToCamp		int 0]=])
    r:invoke(s, [=[loadini]=], [=[General AutoCampRadius int 30]=])
    r:invoke(s, [=[loadini]=], [=[General AutoAssistAt		int 100]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: CheckAggro
    -- ----------------------------------------------------------------------------
end

function M.checkaggro(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[badaggro int local 0]=])
    r:set(s, "badaggro", r.warriorBadAggro or 0)
    if War.mitigate(r) then return end
    local function defensive()
    -- Major defensive cooldowns are scheduled exclusively by War.mitigate.
    -- Never count neutral/bystander spawns as engaged mobs.
    if r.warriorHardEncounter and r:condition(s, [=[!${Me.Buff[Warlord's Tenacity].ID} && ${Me.AltAbilityReady[Imperator's Command]}]=]) and Buffs.aaAllowed(2011) then
        r:invoke(s, [=[aanow]=], [=[2011]=])
    elseif (r.warriorHostileCount or 0)>=2 and r:condition(s, [=[${Me.CombatAbilityReady[${aehealhate}]} && !${Me.Buff[${aehealhate}].ID} && !${Me.Buff[${aeselfbuff}].ID} && ${Me.PctEndurance}>10]=]) then
        r:invoke(s, [=[discnow]=], [=["${aehealhate}"]=])
    elseif (r.warriorHostileCount or 0)>=2 and r:condition(s, [=[${Me.CombatAbilityReady[${aeselfbuff}]} && !${Me.Buff[${aehealhate}].ID} && !${Me.Buff[${aeselfbuff}].ID} && ${Me.PctEndurance}>10]=]) and Buffs.selfStacks(r:get(s,'aeselfbuff')) then
        r:invoke(s, [=[discnow]=], [=["${aeselfbuff}"]=])
    elseif (r.warriorHostileCount or 0)>=1 and r:condition(s, [=[!${Me.ActiveDisc.ID} && ${Me.CombatAbilityReady[${defenseac}]}]=]) then
        r:invoke(s, [=[discqueue]=], [=["${defenseac}"]=])
    end
    end
    local function aggro()
    -- Single-target pickup and threat are handled from confirmed XTargets
    -- before the melee range gate. Area abilities must not pull bystanders.
    if (r.warriorBadAggro or 0)>0 and r:condition(s, [=[${Me.CombatAbilityReady[${aeroar}]}]=]) and War.safeAreaAggro(r) then
        r:invoke(s, [=[discnow]=], [=["${aeroar}"]=])
    elseif (r.warriorBadAggro or 0)>0 and r:condition(s, [=[${Me.AltAbilityReady[Area Taunt]}]=]) and War.safeAreaAggro(r) then
        r:invoke(s, [=[aanow]=], [=[110]=])
    end
    end
    if r:condition(s, [=[${Me.PctHPs}<30]=]) then defensive(); aggro() else aggro(); defensive() end
    -- --Reaction Discs
    if r:condition(s, [=[${Me.CombatAbilityReady[${shieldhit}]} && ${Me.PctHPs}<70 && ${Me.Endurance}>500]=]) then
        r:invoke(s, [=[discnow]=], [=["${shieldhit}"]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[Battle Leap]} && !${Me.Song[Battle Leap].ID} && ${Target.Distance}<50]=]) then
        r:invoke(s, [=[aanow]=], [=[611]=])
    end
end

function M.downtimediscs(r, ...)
    local s = r:frame({}, ...)
    -- Out of Combat
    if r:condition(s, [=[${Me.PctEndurance}>20&&${Group}&&!${Me.Invis}&& !${Me.Sitting}&&!${Me.Combat}&&${Me.XTarget}==0]=]) and War.refreshField(r,r:get(s,'groupac')) then
        return
    end
    if r:condition(s, [=[${Me.PctEndurance}>20&&${Group}&&${Me.CombatAbilityReady[${groupdodge}]}&&!${Me.Invis}&& !${Me.Sitting}&&!${Me.Combat}&&${Me.XTarget}==0&&!${Me.Song[Commanding Voice].ID}]=]) and Buffs.selfStacks(r:get(s,'groupdodge')) then
        r:invoke(s, [=[discnow]=], [=["${groupdodge}"]=])
    elseif r:condition(s, [=[${Me.PctEndurance}<21 && ${Me.Endurance}>313 && ${Me.CombatAbilityReady[${endregen}]} && !${Me.CombatState.Equal[combat]} && !${Me.Invis}]=]) then
        r:invoke(s, [=[discqueue]=], [=["${endregen}"]=])
    elseif r:condition(s, [=[!${Spell[${Me.Aura[1]}].ID} && !${Me.Moving} && !${Me.Invis} && ${Me.State.NotEqual[FEIGN]} && ${Me.CombatAbility[${Spell[${waraura}].RankName}]}&& ${Me.PctEndurance}>10]=]) then
        r:invoke(s, [=[discnow]=], [=["${waraura}"]=])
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
    r:assign(s, [=[changetoini 0]=], false)
    r:invoke(s, [=[setini]=], [=[General acverbose int ${acverbose}]=])
    r:invoke(s, [=[setini]=], [=[General UseMelee int ${UseMelee}]=])
    r:invoke(s, [=[setini]=], [=[General FollowToonName string "${FollowToonName}"]=])
    r:invoke(s, [=[setini]=], [=[General UseFellowship		int ${UseFellowship}]=])
    r:invoke(s, [=[setini]=], [=[General InstantRelease		int ${InstantRelease}]=])
    r:invoke(s, [=[setini]=], [=[General ReturnToCamp		int ${ReturnToCamp}]=])
    r:invoke(s, [=[setini]=], [=[General AutoCampRadius int ${AutoCampRadius}]=])
    do return nil end
end

function M.discqueue(r,spell) return War.discipline(r,spell,true) end
function M.discnow(r,spell) return War.discipline(r,spell,false) end
function M.aanow(r,id) return War.aa(r,id) end
function M.abilitynow(r,name) return War.ability(r,name) end

function M.event_discreject(r,line) return War.rejection(r,line) end

return M
