-- Generated from auto_BRD.mac; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local Bard = require('automacros.bard')
local Catalog = require('automacros.ability_catalog')
local Buffs = require('automacros.buffs')
local Camp = require('automacros.camp')
local M = {}
M.events = {{'mezfailure','Your target cannot be mesmerized#*#'}, {'mezfailure','#1# is immune to mesmerization#*#'},
    {'mezbroken','#1# has been awakened by #2#.'}, {'slowfailure','Your target is immune to changes in its attack speed#*#'}}
M.binds = {}
M.chat = {}

function M.main(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/doevents flush]=])
    r:invoke(s, [=[autoversioncheck]=], [=[9]=])
    r:invoke(s, [=[varsetup]=], [=[]=])
    r:invoke(s, [=[classvarsetup]=], [=[]=])
    r:invoke(s, [=[aliassetup]=], [=[]=])
    r:invoke(s, [=[classaliassetup]=], [=[]=])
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
    if Bard.defense(r) then return end
    local focus,list=Bard.updateFocus(r)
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
    elseif not r:condition({}, [=[${Me.Invis}]=]) then r:call('downtimesongs') end
    r:call('sitcheck')
end
function M.event_mezfailure(r) Bard.mezFailure(r) end
function M.event_mezbroken(r,line,name,breaker) Bard.mezBroken(r,name,breaker) end
function M.event_slowfailure(r) Bard.slowFailure(r) end

function M.classvarsetup(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[classversion	string outer "1.1.0 released 2-28-2018"]=])
    r:declare(s, [=[spellgem		int outer 1]=])
    r:declare(s, [=[aurasong		string outer NULL]=])
    r:declare(s, [=[regensong		string outer NULL]=])
    r:declare(s, [=[song1			string outer NULL]=])
    r:declare(s, [=[song2			string outer NULL]=])
    r:declare(s, [=[song3			string outer NULL]=])
    r:declare(s, [=[song4			string outer NULL]=])
    r:declare(s, [=[song5			string outer NULL]=])
    r:declare(s, [=[slowsong		string outer NULL]=])
    r:declare(s, [=[bmsong			string outer NULL]=])
    r:declare(s, [=[mezsong string outer NULL]=])
    r:declare(s, [=[aoemezsong		string outer NULL]=])
    r:declare(s, [=[aeslowsong		string outer NULL]=])
    if r:condition(s, [=[!${Defined[castready]}]=]) then
        r:declare(s, [=[castready timer outer 0]=])
    end
    r:declare(s, [=[bmsongtimer	timer outer 0]=])
    r:declare(s, [=[aeslowtimer	timer outer 0]=])
    r:declare(s, [=[darkswordtimer timer  outer 0]=])
    r:declare(s, [=[epicsword		string outer NULL]=])
    r:declare(s, [=[darksword		string outer NULL]=])
    -- -Config Options
    r:invoke(s, [=[loadini]=], [=[General FollowToonName string NULLNULLNULLNULLNULL]=])
    r:invoke(s, [=[loadini]=], [=[General UseFellowship 	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General UseMelee		 	int 1]=])
    r:invoke(s, [=[loadini]=], [=[General UseSlow 			int 1]=])
    r:invoke(s, [=[loadini]=], [=[General UseMez 			int 1]=])
    r:invoke(s, [=[loadini]=], [=[General InstantRelease 	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General ReturnToCamp		int 0]=])
    r:invoke(s, [=[loadini]=], [=[General AutoAssistAt		int 98]=])
    r:invoke(s, [=[loadini]=], [=[General BringYourOwnSpells	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General AutoCampRadius		int 60]=])
    -- -Setup Item Variables
    if r:condition(s, [=[${FindItem[Darkened Breath of Harmony].ID}]=]) then
        r:assign(s, [=[darksword Darkened Breath of Harmony]=], false)
    end
    if r:condition(s, [=[${FindItem[Prismatic Dragon Blade].ID}]=]) then
        r:assign(s, [=[epicsword Prismatic Dragon Blade]=], false)
    elseif r:condition(s, [=[${FindItem[Blade of Vesagran].ID}]=]) then
        r:assign(s, [=[epicsword Blade of Vesagran]=], false)
    end
    do return nil end
end

function M.classaliassetup(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/noparse /alias /byos /multiline ; /varset changetoini 1 ; /docommand ${If[${BringYourOwnSpells}==1,/varset BringYourOwnSpells 0,/varset BringYourOwnSpells 1]} ; /echo Toggling Bring Your Own Spells to ${If[${BringYourOwnSpells}==0,OFF,ON]}]=])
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
    if r:condition(s, [=[${Me.CombatAbilityReady["Reflexive Rejoinder"]}&& ${Me.PctEndurance}>10 && ${Group.Member[${Spawn[group cleric].CleanName}].PctMana}<50 && ${Group.Member[${Spawn[group cleric].CleanName}].PctMana}>=1]=]) then
        r:command(s, [=[/docommand /doability "Reflexive Rejoinder"]=])
        r:delay(s, [=[8]=], [=[!${Me.CombatAbilityReady["Reflexive Rejoinder"]}]=])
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
    if r:condition(s, [=[!${Spell[${Me.Aura[1]}].ID} && !${Me.Moving} && !${Me.Invis} && !${Me.Sitting} && ${Me.State.NotEqual[FEIGN]}&&${castready}==0&&!${Me.Combat}&&${Me.XTarget}==0&&${Me.Gem[${aurasong}]}]=]) then
        r:invoke(s, [=[songqueue]=], [=["${aurasong}"]=])
    elseif r:condition(s, [=[!${Me.Moving}&&!${Me.Invis}&&${Me.State.NotEqual[FEIGN]}&&${castready}==0&&!${Me.Combat}&&${Me.XTarget}==0]=]) then
        Bard.scheduleCombat(r,true)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SongQueue
    -- ----------------------------------------------------------------------------
end

function M.songqueue(r, ...)
    local s = r:frame({{[=[nextsong]=], [=[string]=]}}, ...)
    if not Buffs.songAllowed(r:get(s,'nextsong')) then return end
    if r:get(s,'nextsong')==r:get({},'slowsong') and Buffs.targetBlocked(r:get(s,'nextsong')) then return end
    if r:condition(s, [=[!${Me.Gem[${nextsong}]}]=]) then
        do return nil end
    end
    if r:condition(s, [=[${Me.Casting.ID}]=]) then
        r:command(s, [=[/stopcast]=])
    end
    r:delay(s, [=[10]=], [=[!${Me.Casting.ID}]=])
    -- A held/repeating bard song can keep Casting.ID occupied even after
    -- castready expires. This existing inter-song pause is a safe AA slot.
    if Bard.selo(r) then r:delay(s, [=[1]=], [=[]=]) end
    Bard.beforeSong(r, r:get(s, "nextsong"))
    r:command(s, [=[/cast ${Me.Gem[${nextsong}]}]=])
    r:assign(s, [=[castready ${Math.Calc[(${Spell[${nextsong}].MyCastTime.Raw}/100)+5]}]=], false)
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SetupSpells
    -- ----------------------------------------------------------------------------
end

function M.setupspells(r, ...)
    local s = r:frame({}, ...)
    -- ---SONG 1
    Catalog.select(r,'brd','song1')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${song1}]}&&${Me.Book[${song1}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'song1',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${song1}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---SONG 2
    Catalog.select(r,'brd','song2')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${song2}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'song2',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${song2}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---SONG 3
    Catalog.select(r,'brd','song3')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${song3}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'song3',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${song3}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---SONG 4
    Catalog.select(r,'brd','song4')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${song4}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'song4',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${song4}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---SONG 5
    Catalog.select(r,'brd','song5')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${song5}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'song5',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${song5}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- --Broken Mirror Song
    Catalog.select(r,'brd','bmsong')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${bmsong}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'bmsong',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${bmsong}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- Single-target mez replaces the indiscriminate area mez gem.
    Bard.configureMez(r)
    -- ---Aura Song
    Catalog.select(r,'brd','aurasong')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${aurasong}]}&&${Me.Book[${aurasong}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'aurasong',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${aurasong}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- Select actually learned and memorized slow ranks from the catalog.
    Bard.configureControl(r,'slow',false)
    Bard.configureControl(r,'areaSlow',false)
    -- ---Regen Song
    Catalog.select(r,'brd','regensong')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${regensong}]}&&${Me.Book[${regensong}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'regensong',r:get({},'spellgem'),'brd')
    end
    if r:condition(s, [=[${Me.Book[${regensong}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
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
    r:assign(s, [=[changetoini 0]=], false)
    r:invoke(s, [=[setini]=], [=[General acverbose int ${acverbose}]=])
    r:invoke(s, [=[setini]=], [=[General FollowToonName string "${FollowToonName}"]=])
    r:invoke(s, [=[setini]=], [=[General UseFellowship		int ${UseFellowship}]=])
    r:invoke(s, [=[setini]=], [=[General UseMelee			int ${UseMelee}]=])
    r:invoke(s, [=[setini]=], [=[General UseSlow int ${UseSlow}]=])
    r:invoke(s, [=[setini]=], [=[General UseMez int ${UseMez}]=])
    r:invoke(s, [=[setini]=], [=[General InstantRelease		int ${InstantRelease}]=])
    r:invoke(s, [=[setini]=], [=[General ReturnToCamp		int ${ReturnToCamp}]=])
    r:invoke(s, [=[setini]=], [=[General BringYourOwnSpells	int ${BringYourOwnSpells}]=])
    r:invoke(s, [=[setini]=], [=[General AutoCampRadius		int ${AutoCampRadius}]=])
    do return nil end
end

return M
