-- Generated from auto_CLR.mac; original class selections retained.
-- Native Lua functions, branches and loops with a shared MQ TLO adapter.
local Tank = require('automacros.tank')
local Catalog = require('automacros.ability_catalog')
local M = {}
M.events = {}
M.binds = {}
M.chat = {}

M.chat[#M.chat+1] = [=[group]=]
M.chat[#M.chat+1] = [=[tell]=]
M.chat[#M.chat+1] = [=[raid]=]
M.events[#M.events+1] = {[=[gomana]=], [=[You have been granted a gift of#*#]=]}
M.events[#M.events+1] = {[=[gomoff]=], [=[Your gift of#*#mana fades.]=]}
M.events[#M.events+1] = {[=[buff]=], [=[Your #1# spell has worn off of #*#.]=]}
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
    local s = r:frame({}, ...)
    r:invoke(s, [=[tankchangecheck]=], [=[]=])
    r:invoke(s, [=[configheal]=], [=[]=])
    if Tank.priorityHeal(r, s) then return end
    if Tank.priorityPullerHeal(r,s) then return end
    if Catalog.refresh(r,'clr') then return end
    r:invoke(s, [=[extraheal]=], [=[]=])
    if r:condition(s, [=[${Me.Song["Touch of the Divine"].ID}]=]) then
        r:invoke(s, [=[dalogic]=], [=[]=])
    end
    if r:condition(s, [=[(${Me.PctAggro}>90||${Me.XTarget[2].PctAggro}>90||${Me.XTarget[3].PctAggro}>90)&&(${Me.PctHPs}<=${grouphealpoint})&&(!${Me.Buff[Sanctuary].ID})]=]) then
        r:invoke(s, [=[aggrocheck]=], [=[]=])
    end
    if r:condition(s, [=[!${Me.Casting.ID}&&(${Me.XTarget[1].ID}||!${Me.Invis})]=]) then
        r:invoke(s, [=[healxt]=], [=[]=])
    end
    if r:condition(s, [=[!${Me.Casting.ID}&&(${Me.XTarget[1].ID}||!${Me.Invis})]=]) then
        r:invoke(s, [=[healgroup]=], [=[]=])
    end
    if r:condition(s, [=[(${AutoRez}==1)&&(!${Me.Moving})&&(!${Me.Invis})&&!${Me.Hovering}]=]) then
        r:invoke(s, [=[rezcheck]=], [=[]=])
    end
    if r:condition(s, [=[(${Me.PctMana}<=98)&&!${Me.Moving}&&!${Me.Invis}]=]) then
        r:invoke(s, [=[medtime]=], [=[]=])
    end
    if r:condition(s, [=[(${Me.PctMana}>=30)&&(!${Me.Casting.ID})&&(!${Me.XTarget[1].ID})&&(!${Me.Invis})&&!${MoveTo.Moving}&& !${Group.Member[${tankname}].Hovering} && ${Group.Member[${tankname}].Type.NotEqual[Corpse]} &&${Group.Member[${tankname}].PctHPs}>=1&&${BuffRecastTimer}==0]=]) then
        r:invoke(s, [=[buffcheck]=], [=[]=])
    end
    if r:condition(s, [=[(${Me.PctMana}>=30)&&(!${Me.Casting.ID})&&(!${Me.XTarget[1].ID})&&(!${Me.Invis})&&!${MoveTo.Moving}&&${groupbufftimer}==0]=]) then
        r:invoke(s, [=[buffgroup]=], [=[]=])
    end
    do return nil end
end

function M.classvarsetup(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[classversion 	string outer "5.0 / compatibility 9.1"]=])
    Tank.initialize(r, s)
    -- -Declare spell variables
    r:declare(s, [=[spellgem				int             outer 1]=])
    r:declare(s, [=[promgem				int             outer 0]=])
    r:declare(s, [=[divinegem				int             outer 0]=])
    r:declare(s, [=[wardspell		        string          outer NULL]=])
    r:declare(s, [=[remedyheal1	        string          outer NULL]=])
    r:declare(s, [=[remedyheal2	        string          outer NULL]=])
    r:declare(s, [=[patchheal		        string          outer NULL]=])
    r:declare(s, [=[patchheal2		        string          outer NULL]=])
    r:declare(s, [=[groupfastheal	        string          outer NULL]=])
    r:declare(s, [=[groupheal		        string          outer NULL]=])
    r:declare(s, [=[promheal		        string          outer NULL]=])
    r:declare(s, [=[bigheal1		        string          outer NULL]=])
    r:declare(s, [=[bigheal2		        string          outer NULL]=])
    r:declare(s, [=[yaulpspell		        string          outer NULL]=])
    r:declare(s, [=[stunnuke		        string          outer NULL]=])
    r:declare(s, [=[healnuke1		        string          outer NULL]=])
    r:declare(s, [=[healnuke2		        string          outer NULL]=])
    r:declare(s, [=[nukeheal1		        string          outer NULL]=])
    r:declare(s, [=[nukeheal2		        string          outer NULL]=])
    r:declare(s, [=[healpoint				int             outer 80]=])
    r:declare(s, [=[grouphealpoint			int             outer 75]=])
    r:declare(s, [=[bighealpoint			int             outer 60]=])
    r:declare(s, [=[patchhealpoint			int             outer 44]=])
    r:declare(s, [=[patchheal2point		int             outer 34]=])
    r:declare(s, [=[clickhealpoint			int             outer 35]=])
    r:declare(s, [=[reversenpcid			int             outer 0]=])
    r:declare(s, [=[reztimer				timer           outer 0]=])
    r:declare(s, [=[hottimer				timer           outer 0]=])
    r:declare(s, [=[bufftimer				timer           outer 0]=])
    r:declare(s, [=[groupbufftimer			timer           outer 0]=])
    r:declare(s, [=[ReverseDS				string          outer NULL]=])
    r:declare(s, [=[SelfBuff				string          outer NULL]=])
    r:declare(s, [=[GroupHPBuff			string          outer NULL]=])
    r:declare(s, [=[GroupBuff				string          outer NULL]=])
    r:declare(s, [=[TankBuff				string          outer NULL]=])
    r:declare(s, [=[GroupVieBuff			string          outer NULL]=])
    r:declare(s, [=[GroupSymbolBuff		string          outer NULL]=])
    r:declare(s, [=[StunLevel				int             outer 0]=])
    r:declare(s, [=[SymbolBuff		        string          outer NULL]=])
    r:declare(s, [=[HPBuff			        string          outer NULL]=])
    r:declare(s, [=[aurabuff1 		        string          outer NULL]=])
    r:declare(s, [=[aurabuff2 		        string          outer NULL]=])
    r:declare(s, [=[DivineBuff		        string          outer NULL]=])
    r:declare(s, [=[NoCures				int             outer 0]=])
    r:declare(s, [=[PromisedTimer			timer			outer 0]=])
    r:declare(s, [=[GroupBuffRecast    	int 			outer 0]=])
    r:declare(s, [=[GroupDeBuffed			int 			outer 0]=])
    r:declare(s, [=[TankBuffRecast     	int 			outer 0]=])
    r:declare(s, [=[DivineBuffRecast   	int 			outer 0]=])
    r:declare(s, [=[SymbolBuffRecast   	int 			outer 0]=])
    r:declare(s, [=[HPBuffRecast       	int 			outer 0]=])
    r:declare(s, [=[ShiningBuffRecast  	int 			outer 0]=])
    r:declare(s, [=[GroupVieBuffRecast 	int 			outer 0]=])
    r:declare(s, [=[BuffRecastTimer		timer 			outer 0]=])
    r:declare(s, [=[ClickHealTimer			timer 			outer 0]=])
    r:declare(s, [=[CureTimer				timer 			outer 0]=])
    r:declare(s, [=[healspellrange     	int 			outer 200]=])
    r:declare(s, [=[promhealrange      	int 			outer 200]=])
    r:declare(s, [=[grouphealrange     	int 			outer 100]=])
    r:declare(s, [=[GoMana 				int 			outer 0]=])
    r:declare(s, [=[Emeralds				int 			outer 0]=])
    r:declare(s, [=[Pearls					int 			outer 0]=])
    r:declare(s, [=[TankBuffMatch 			string 			outer NULL]=])
    r:declare(s, [=[epicshield				string 			outer NULL]=])
    r:declare(s, [=[epicwand				string 			outer NULL]=])
    r:declare(s, [=[cleanaura1				string 			outer NULL]=])
    r:declare(s, [=[cleanaura2				string 			outer NULL]=])
    r:declare(s, [=[extrahealcasttime 		timer 			outer 0]=])
    r:declare(s, [=[oldtank				string 			outer NULL]=])
    r:declare(s, [=[newtank				int 			outer 0]=])
    r:declare(s, [=[ShitOnCursor			string 			outer NULL]=])
    r:declare(s, [=[CursorTimer			timer  			outer 0]=])
    r:declare(s, [=[DurationMod			float 			outer 1]=])
    -- -Grab Options from INI
    r:invoke(s, [=[loadini]=], [=[Spells mountitem		string "Bracelet of the Severed Hand"]=])
    r:invoke(s, [=[loadini]=], [=[General AutoRez 			int 1]=])
    r:invoke(s, [=[loadini]=], [=[General pethealpoint		int 0]=])
    r:invoke(s, [=[loadini]=], [=[General tbmhealpoint		int 65]=])
    r:invoke(s, [=[loadini]=], [=[General raidhealpoint		int 65]=])
    r:invoke(s, [=[loadini]=], [=[General Manatonuke		int 40]=])
    r:invoke(s, [=[loadini]=], [=[General usepromheals		int 1]=])
    r:invoke(s, [=[loadini]=], [=[General DivineBuffOn		int 0]=])
    r:invoke(s, [=[loadini]=], [=[General usedruid			int 0]=])
    r:invoke(s, [=[loadini]=], [=[General FollowToonName string NULLNULLNULLNULLNULL]=])
    r:invoke(s, [=[loadini]=], [=[General ReturnToCamp		int 0]=])
    r:invoke(s, [=[loadini]=], [=[General AutoCampRadius int 30]=])
    r:invoke(s, [=[loadini]=], [=[General UseFellowship 	int 1]=])
    r:invoke(s, [=[loadini]=], [=[General InstantRelease 	int 1]=])
    r:invoke(s, [=[loadini]=], [=[General qmtarget		 	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General UseMelee		 	int 0]=])
    r:invoke(s, [=[loadini]=], [=[General AutoAssistAt		int 98]=])
    r:invoke(s, [=[loadini]=], [=[General BringYourOwnSpells	int 0]=])
    -- -Set Variables for Character
    if r:condition(s, [=[${Me.AltAbility[Spell Casting Reinforcement].Rank}==1]=]) then
        r:assign(s, [=[DurationMod 1.15]=], false)
    end
    if r:condition(s, [=[${Me.AltAbility[Spell Casting Reinforcement].Rank}==2]=]) then
        r:assign(s, [=[DurationMod 1.3]=], false)
    end
    if r:condition(s, [=[${Me.AltAbility[Spell Casting Reinforcement].Rank}==3]=]) then
        r:assign(s, [=[DurationMod 1.5]=], false)
    end
    if r:condition(s, [=[${Me.AltAbility[Spell Casting Reinforcement].Rank}==4]=]) then
        r:assign(s, [=[DurationMod 1.7]=], false)
    end
    if r:condition(s, [=[${Me.AltAbility[Spell Casting Reinforcement].Rank}==5]=]) then
        r:assign(s, [=[DurationMod 1.9]=], false)
    end
    if r:condition(s, [=[${FindItem[Harmony of the Soul].ID}]=]) then
        r:assign(s, [=[epicshield Harmony of the Soul]=], false)
    elseif r:condition(s, [=[${FindItem[Aegis of Superior Divinity].ID}]=]) then
        r:assign(s, [=[epicshield Aegis of Superior Divinity]=], false)
    end
    if r:condition(s, [=[${FindItem[Water Sprinkler of Nem Ankh].ID}]=]) then
        r:assign(s, [=[epicwand Water Sprinkler of Nem Ankh]=], false)
    end
    r:assign(s, [=[Emeralds ${FindItem[=Emerald].StackCount}]=], false)
    r:assign(s, [=[Pearls ${FindItem[=Pearl].StackCount}]=], false)
    if r:condition(s, [=[!${FindItem[${mountitem}].ID}]=]) then
        r:command(s, [=[/echo No mount detected will sit and stand only]=])
    end
    if r:condition(s, [=[${MakeCamp.Status.Equal[ON]}]=]) then
        r:command(s, [=[/makecamp off]=])
    end
    if r:condition(s, [=[${ReturnToCamp}==1]=]) then
        r:command(s, [=[/echo Warning: Cleric is set to Camp]=])
    end
    do return nil end
    -- ALIASES for ingame commands
end

function M.classaliassetup(r, ...)
    local s = r:frame({}, ...)
    -- -Alias setup for Ini
    r:command(s, [=[/noparse /alias /divinebuff /multiline ; /docommand ${If[${DivineBuffOn}==1,/varset DivineBuffOn 0,/varset DivineBuffOn 1]} ; /docommand ${If[${Me.Gem[${promheal}]}==${spellslots},/varcalc divinegem ${spellslots}-1,/varset divinegem ${spellslots}]} ; /varset changetoini 1 ; /echo Toggling ${DivineBuff} to ${If[${DivineBuffOn}==0,OFF,ON]}]=])
    r:command(s, [=[/noparse /alias /promised /multiline ; /docommand ${If[${usepromheals}==1,/varset usepromheals 0,/varset usepromheals 1]} ; /docommand ${If[${Me.Gem[${DivineBuff}]}==${spellslots},/varcalc promgem ${spellslots}-1,/varset promgem ${spellslots}]} ; /varset changetoini 1 ; /echo Toggling Promised Heals to ${If[${usepromheals}==0,OFF,ON]}]=])
    r:command(s, [=[/noparse /alias /autorez /multiline ; /docommand ${If[${AutoRez}==1,/varset AutoRez 0,/varset AutoRez 1]} ; /varset changetoini 1 ; /echo Setting AutoRez to ${If[${AutoRez}==0,OFF,ON]}]=])
    r:command(s, [=[/noparse /alias /usedruid /multiline ; /docommand ${If[${usedruid}==1,/varset usedruid 0,/varset usedruid 1]} ; /varset changetoini 1 ; /echo Setting Use Druid Buffs to ${If[${usedruid}==0,OFF,ON]}]=])
    r:command(s, [=[/noparse /alias /manatonuke /multiline ; /varset changetoini 1 ; /docommand /varset Manatonuke]=])
    r:command(s, [=[/noparse /alias /pethealpoint /multiline ; /varset changetoini 1 ; /docommand /varset pethealpoint]=])
    r:command(s, [=[/noparse /alias /tbmhealpoint /multiline ; /varset changetoini 1 ; /docommand /varset tbmhealpoint]=])
    r:command(s, [=[/noparse /alias /raidhealpoint /multiline ; /varset changetoini 1 ; /docommand /varset raidhealpoint]=])
    r:command(s, [=[/noparse /alias /mountitem /multiline ; /varset changetoini 1 ; /docommand /varset mountitem]=])
    r:command(s, [=[/noparse /alias /newtank /docommand /varset newtank 1]=])
    r:command(s, [=[/noparse /alias /qmtarget /multiline ; /varset changetoini 1 ; /docommand ${If[${Spawn[id ${Target.ID} group].ID},/varset qmtarget ${Target.ID},/varset qmtarget 0]} ; /echo Toggling Quiet Miracle on Cast on ${If[${qmtarget}==0,Noone,${Spawn[id ${qmtarget}].CleanName}]}]=])
    r:command(s, [=[/noparse /alias /byos /multiline ; /varset changetoini 1 ; /docommand ${If[${BringYourOwnSpells}==1,/varset BringYourOwnSpells 0,/varset BringYourOwnSpells 1]} ; /echo Toggling Bring Your Own Spells to ${If[${BringYourOwnSpells}==0,OFF,ON]}]=])
    r:command(s, [=[/noparse /alias /nocures /multiline ; /docommand /varset NoCures 1 ; /echo WILL NOT CAST ANY CURES]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: INIChanges
    -- ----------------------------------------------------------------------------
end

function M.inichanges(r, ...)
    local s = r:frame({}, ...)
    r:assign(s, [=[changetoini 0]=], false)
    r:invoke(s, [=[setini]=], [=[General FollowToonName string "${FollowToonName}"]=])
    r:invoke(s, [=[setini]=], [=[General acverbose			int	${acverbose}]=])
    r:invoke(s, [=[setini]=], [=[General usepromheals		int ${usepromheals}]=])
    r:invoke(s, [=[setini]=], [=[General DivineBuffOn		int ${DivineBuffOn}]=])
    r:invoke(s, [=[setini]=], [=[General AutoRez			int ${AutoRez}]=])
    r:invoke(s, [=[setini]=], [=[General pethealpoint		int ${pethealpoint}]=])
    r:invoke(s, [=[setini]=], [=[General tbmhealpoint		int ${tbmhealpoint}]=])
    r:invoke(s, [=[setini]=], [=[General raidhealpoint		int ${raidhealpoint}]=])
    r:invoke(s, [=[setini]=], [=[General UseFellowship		int ${UseFellowship}]=])
    r:invoke(s, [=[setini]=], [=[General InstantRelease		int ${InstantRelease}]=])
    r:invoke(s, [=[setini]=], [=[General ReturnToCamp		int ${ReturnToCamp}]=])
    r:invoke(s, [=[setini]=], [=[General AutoCampRadius int ${AutoCampRadius}]=])
    r:invoke(s, [=[setini]=], [=[General qmtarget			int ${qmtarget}]=])
    r:invoke(s, [=[setini]=], [=[General UseMelee			int ${UseMelee}]=])
    r:invoke(s, [=[setini]=], [=[General BringYourOwnSpells	int ${BringYourOwnSpells}]=])
    if r:condition(s, [=[${Manatonuke}<20]=]) then
        r:command(s, [=[/echo Invalid Manatonuke value must be above 20 - Setting 100 to disable]=])
        r:assign(s, [=[Manatonuke 100]=], false)
    else
        r:invoke(s, [=[setini]=], [=[General Manatonuke			int ${Manatonuke}]=])
    end
    r:invoke(s, [=[setini]=], [=[General usedruid			int ${usedruid}]=])
    r:invoke(s, [=[setini]=], [=[Spells  mountitem		 string "${mountitem}"]=])
    do return nil end
end

function M.setupspells(r, ...)
    local s = r:frame({}, ...)
    -- ---Ward Spell Slot 1 or Heal over time for low level
    Catalog.select(r,'clr','wardspell')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${wardspell}]}&&${Me.Book[${wardspell}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'wardspell',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${wardspell}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---Remedy Slot 2 and 3
    Catalog.select(r,'clr','remedyheal1')
    Catalog.select(r,'clr','remedyheal2')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${remedyheal1}]}&&${Me.Book[${remedyheal1}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'remedyheal1',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${remedyheal1}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${remedyheal2}]}&&${Me.Book[${remedyheal2}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'remedyheal2',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${remedyheal2}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---Patch Heals Slot 4
    Catalog.select(r,'clr','patchheal')
    Catalog.select(r,'clr','patchheal2')
    if r:get({},'patchheal2')~='NULL' then
        r:set({},'patchhealpoint',44);r:set({},'patchheal2point',34)
    end
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${patchheal}]}&&${Me.Book[${patchheal}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'patchheal',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${patchheal}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${patchheal2}]}&&${Me.Book[${patchheal2}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'patchheal2',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${patchheal2}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---Group Heals Slot 5
    Catalog.select(r,'clr','groupheal')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${groupheal}]}&&${Me.Book[${groupheal}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'groupheal',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${groupheal}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---Group Fast Heal 103+ Only
    Catalog.select(r,'clr','groupfastheal')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${groupfastheal}]}&&${Me.Book[${groupfastheal}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'groupfastheal',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${groupfastheal}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---Yaulp Setup Pre-91 AA
    Catalog.select(r,'clr','yaulpspell')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${yaulpspell}]}&&${Me.Book[${yaulpspell}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'yaulpspell',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${yaulpspell}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- ---Renewal Big Heal Lines
    Catalog.select(r,'clr','bigheal1')
    Catalog.select(r,'clr','bigheal2')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${bigheal1}]}&&${Me.Book[${bigheal1}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'bigheal1',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${bigheal1}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${bigheal2}]}&&${Me.Book[${bigheal2}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${bigheal2}" ${spellgem}
    -- /if (${Me.Book[${bigheal2}]}) /varcalc spellgem ${spellgem}+1
    -- ---Heal Tank and Nuke Tanks Target
    Catalog.select(r,'clr','healnuke1')
    Catalog.select(r,'clr','healnuke2')
    if r:condition(s, [=[!${Me.Gem[${spellgem}].Name.Equal[${healnuke1}]}&&${Me.Book[${healnuke1}]}&&${BringYourOwnSpells}!=1]=]) then
        Catalog.mem(r,'healnuke1',r:get({},'spellgem'),'clr')
    end
    if r:condition(s, [=[${Me.Book[${healnuke1}]}]=]) then
        r:assign(s, [=[spellgem ${spellgem}+1]=], true)
    end
    -- /if (!${Me.Gem[${spellgem}].Name.Equal[${healnuke2}]}&&${Me.Book[${healnuke2}]}&&${BringYourOwnSpells}!=1) /call MemSpells "${healnuke2}" ${spellgem}
    -- /if (${Me.Book[${healnuke2}]}) /varcalc spellgem ${spellgem}+1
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
    if r:condition(s, [=[${DivineBuffOn}==1]=]) then
        r:assign(s, [=[promgem ${spellslots}-1]=], true)
    else
        r:assign(s, [=[promgem ${spellslots}]=], false)
    end
    -- --Group Buff All Levels starts at 45
    Catalog.select(r,'clr','GroupHPBuff')
    -- --Self Buff for Mana Regen and armor
    Catalog.select(r,'clr','SelfBuff')
    -- --Tank Buff Traditionally Shining Series of Buffs
    Catalog.select(r,'clr','TankBuff')
    r:assign(s, [=[TankBuffMatch Shining Defense]=], false)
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
    if r:condition(s, [=[${Me.Gem[${DivineBuff}]}]=]) then
        r:assign(s, [=[divinegem ${Me.Gem[${DivineBuff}]}]=], false)
    end
    if r:condition(s, [=[${Me.Gem[${promheal}]}]=]) then
        r:assign(s, [=[promgem ${Me.Gem[${promheal}]}]=], false)
    end
    if r:condition(s, [=[${DivineBuffOn}==1&&!${Me.Gem[${DivineBuff}]}]=]) then
        r:assign(s, [=[divinegem ${spellslots}-1]=], true)
        r:assign(s, [=[promgem ${spellslots}]=], false)
        Catalog.mem(r,'DivineBuff',r:get({},'divinegem'),'clr')
        Catalog.mem(r,'promheal',r:get({},'promgem'),'clr')
    elseif r:condition(s, [=[${usepromheals}==1&&!${Me.Gem[${promheal}]}]=]) then
        r:assign(s, [=[promgem ${spellslots}]=], false)
        Catalog.mem(r,'promheal',r:get({},'promgem'),'clr')
    end
    -- -Setup Group Buff
    if r:condition(s, [=[${usedruid}==1]=]) then
        r:assign(s, [=[GroupBuff ${GroupSymbolBuff}]=], false)
    else
        r:assign(s, [=[GroupBuff ${GroupHPBuff}]=], false)
    end
    Catalog.complete(r,'clr')
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: ExtraHeal - Extra Actions to Perform
    -- ----------------------------------------------------------------------------
end

function M.extraheal(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[(${numoftargets}>2||${Me.XTarget[1].Named}) && !${Me.Casting.ID} && ${extrahealcasttime}==0&&(${Me.XTarget[1].ID})]=]) then
        r:assign(s, [=[extrahealcasttime 20]=], false)
        -- ---First Line of Defence
        if r:condition(s, [=[${Me.AltAbilityReady[1472]}&&${Spell[${Me.AltAbility[1472]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[1472]=])
        elseif r:condition(s, [=[${Me.AltAbilityReady[8500]}&&${Spell[${Me.AltAbility[8500]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[8500]=])
        elseif r:condition(s, [=[!${Me.Buff[Healing Frenzy].ID} && ${Me.AltAbilityReady[997]}&&${Spell[${Me.AltAbility[997]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[997]=])
        elseif r:condition(s, [=[!${Me.Buff[Third Spire of Divinity].ID} && ${Me.AltAbilityReady[38]}&&${Spell[${Me.AltAbility[38]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[38]=])
            -- ---Second Ability to go with First Line
        elseif r:condition(s, [=[!${Me.Buff[Channeling the Divine].ID} && ${Me.AltAbilityReady[515]}&&${Spell[${Me.AltAbility[515]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[515]=])
        elseif r:condition(s, [=[!${Me.Buff[Improved Twincast].ID} && ${Me.AltAbilityReady[706]}&&${Spell[${Me.AltAbility[706]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[706]=])
        elseif r:condition(s, [=[${Me.AltAbilityReady[6488]}&&${Spell[${Me.AltAbility[6488]}].Stacks}]=]) then
            r:invoke(s, [=[aanow]=], [=[6488]=])
        end
    end
    if r:condition(s, [=[${Group} && ${Window[MMGW_ManageWnd].Child[MMGW_SuspendButton].Enabled} && ${Mercenary.State.Equal[DEAD]}]=]) then
        r:command(s, [=[/notify MMGW_ManageWnd MMGW_SuspendButton LeftMouseUp]=])
        r:delay(s, [=[2s]=], [=[${Spawn[mercenary ${Group.Member[1].ID}].ID}]=])
    end
    if r:condition(s, [=[(${MoveTo.Moving} || ${Stick.Status.Equal[ON]} || ${AdvPath.Following}) && ${Me.Buff[Selo].ID} && ${Me.Mount.ID} && !${Me.XTarget[1].ID}]=]) then
        r:command(s, [=[/dismount]=])
    end
    if r:condition(s, [=[${UseMelee}==1&&${Me.Mount.ID}]=]) then
        r:command(s, [=[/dismount]=])
        if r:condition(s, [=[${FindItem[${mountitem}].ID}]=]) then
            r:assign(s, [=[mountitem NULL]=], false)
            r:command(s, [=[/echo You are set to melee clearing out mountitem. Remember to use mountitem toggle to set mount back up.]=])
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: ConfigHeal
    -- ----------------------------------------------------------------------------
end

function M.configheal(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Select[${Zone.ID},795,796]}==0 && !${Raid.Members}]=]) then
        if r:condition(s, [=[${Me.XTarget}>2||${Me.XTarget[1].Named}]=]) then
            if r:condition(s, [=[${healpoint}!=90]=]) then
                r:assign(s, [=[healpoint 90]=], false)
                r:assign(s, [=[grouphealpoint 75]=], false)
                r:assign(s, [=[bighealpoint 60]=], false)
            end
        elseif r:condition(s, [=[${Me.XTarget[1].Level}>=${Me.Level}]=]) then
            if r:condition(s, [=[${healpoint}!=85]=]) then
                r:assign(s, [=[healpoint 85]=], false)
                r:assign(s, [=[grouphealpoint 75]=], false)
                r:assign(s, [=[bighealpoint 60]=], false)
            end
        elseif r:condition(s, [=[${Me.XTarget[1].Level}>=${Math.Calc[${Me.Level}-5]}]=]) then
            if r:condition(s, [=[${healpoint}!=80]=]) then
                r:assign(s, [=[healpoint 80]=], false)
                r:assign(s, [=[grouphealpoint 75]=], false)
                r:assign(s, [=[bighealpoint 60]=], false)
            end
        else
            if r:condition(s, [=[${healpoint}!=70]=]) then
                r:assign(s, [=[healpoint 70]=], false)
                r:assign(s, [=[grouphealpoint 75]=], false)
                r:assign(s, [=[bighealpoint 60]=], false)
            end
        end
    elseif r:condition(s, [=[${healpoint}!=${tbmhealpoint}&& !${Raid.Members}]=]) then
        r:assign(s, [=[healpoint ${tbmhealpoint}]=], false)
        r:assign(s, [=[grouphealpoint ${tbmhealpoint}-5]=], true)
        r:assign(s, [=[bighealpoint ${tbmhealpoint}-10]=], true)
    elseif r:condition(s, [=[${healpoint}!=${raidhealpoint}&& ${Raid.Members}]=]) then
        r:assign(s, [=[healpoint ${raidhealpoint}]=], false)
        r:assign(s, [=[grouphealpoint ${raidhealpoint}-5]=], true)
        r:assign(s, [=[bighealpoint ${raidhealpoint}-10]=], true)
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Group HealQueue
    -- ----------------------------------------------------------------------------
end

function M.healqueue(r, ...)
    local s = r:frame({{[=[nextid]=], [=[int]=]}}, ...)
    r:declare(s, [=[nexthealspell		string local NULL]=])
    r:declare(s, [=[groupmembertoheal	string local ${Spawn[ID ${nextid}].Name}]=])
    -- ===Check to see if we can heal
    if r:condition(s, [=[!${Spawn[id ${nextid}].ID}]=]) then
        do return nil end
    end
    if r:condition(s, [=[${Spawn[id ${nextid}].FeetWet}!=${Me.FeetWet}]=]) then
        do return nil end
    end
    if r:condition(s, [=[${Spawn[id ${nextid}].Hovering}||${Spawn[id ${nextid}].Type.Equal[Corpse]}]=]) then
        do return nil end
    end
    if r:condition(s, [=[${Me.Buff[Withering Physicality XIII].ID} && ${Me.Buff[Withering Faith XIII].ID}&& ${Me.AltAbilityReady[41]}]=]) then
        r:invoke(s, [=[aanow]=], [=[41 ${Me.ID}]=])
    end
    if r:condition(s, [=[${Me.Buff[Withering Physicality XIII].ID} && ${Me.Buff[Withering Faith XIII].ID}&& ${Me.AltAbilityReady[626]}]=]) then
        r:invoke(s, [=[aanow]=], [=[626 ${Me.ID}]=])
    end
    -- ====Cleric AAs before heals
    if r:condition(s, [=[${nextid}==${Me.ID}&&${Spawn[id ${nextid}].PctHPs}<=${healpoint}&&(${Me.AltAbilityReady[Divine Retribution]})]=]) then
        r:invoke(s, [=[aanow]=], [=[392]=])
    end
    if r:condition(s, [=[${nextid}==${tankid} && ${Spawn[id ${nextid}].PctHPs}>${bighealpoint} && (${Me.XTarget}>2||${Spawn[id ${Me.XTarget[1].ID} radius 100].Named})]=]) then
        if r:condition(s, [=[${Me.AltAbilityReady[463]}]=]) then
            r:invoke(s, [=[aanow]=], [=[463 ${tankid}]=])
        end
        if r:condition(s, [=[${Me.AltAbilityReady[1065]}]=]) then
            r:invoke(s, [=[aanow]=], [=[1065 ${tankid}]=])
        end
    end
    -- =====Determine which heal to use
    if r:condition(s, [=[(${Me.SpellReady[${patchheal2}]})&&(${Spawn[id ${nextid}].PctHPs}<=${patchheal2point})&&(${Spawn[id ${nextid}].PctHPs}>=1)&&${Me.XTarget}>=1&&${Me.CurrentMana}>${Spell[${patchheal2}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${patchheal2}]=], false)
    elseif r:condition(s, [=[(${Me.AltAbilityReady[Burst of Life]})&&(${Spawn[id ${nextid}].PctHPs}<=${clickhealpoint})&&${ClickHealTimer}==0&&${Me.XTarget}>=1]=]) then
        r:assign(s, [=[ClickHealTimer 20]=], false)
        r:invoke(s, [=[aanow]=], [=[7689 ${nextid}]=])
    elseif r:condition(s, [=[(${Spawn[id ${nextid}].PctHPs}<=${clickhealpoint})&&(${Me.AltAbilityReady[Divine Arbitration]})&&${ClickHealTimer}==0&&${Spawn[id ${nextid}].Type.NotEqual[Pet]}&&${Me.XTarget}>=1]=]) then
        r:assign(s, [=[ClickHealTimer 20]=], false)
        r:invoke(s, [=[aanow]=], [=[169]=])
        if r:condition(s, [=[${Me.AltAbilityReady[38]}]=]) then
            r:invoke(s, [=[aanow]=], [=[38]=])
        end
    elseif r:condition(s, [=[${FindItem[${epicshield}].ID} && ${FindItem[${epicshield}].Timer}==0 && ${Spawn[id ${nextid}].PctHPs}<=${clickhealpoint}&&${ClickHealTimer}==0&&${Spawn[id ${nextid}].Type.NotEqual[Pet]}&&${Me.XTarget}>=1]=]) then
        r:assign(s, [=[ClickHealTimer 20]=], false)
        r:invoke(s, [=[itemnow]=], [=["${epicshield}"]=])
    elseif r:condition(s, [=[(${Me.SpellReady[${patchheal}]})&&(${Spawn[id ${nextid}].PctHPs}<=${patchhealpoint})&&(${Spawn[id ${nextid}].PctHPs}>=1)&&${Me.XTarget}>=1&&${Me.CurrentMana}>${Spell[${patchheal}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${patchheal}]=], false)
    elseif not (r:number(s,'${nextid}')==r:get(s,'tankid') and Tank.hardEncounter(r)) and r:condition(s, [=[(${Me.SpellReady[${wardspell}]})&&(${Spawn[id ${nextid}].PctHPs}<=${bighealpoint})&&${Spawn[id ${nextid}].Type.NotEqual[Pet]}&&${Me.XTarget}>=1&&!${Target.Buff[${wardspell}].ID}&&${hottimer}==0&&${Me.CurrentMana}>${Spell[${wardspell}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${wardspell}]=], false)
        r:assign(s, [=[hottimer ${Spell[${wardspell}].Duration.TotalSeconds}*${DurationMod}*10]=], true)
    elseif r:condition(s, [=[(${Me.SpellReady[${bigheal1}]})&&(${Spawn[id ${nextid}].PctHPs}<=${bighealpoint})&&${Me.CurrentMana}>${Spell[${bigheal1}].Mana}&&${NoCures}!=1]=]) then
        r:assign(s, [=[nexthealspell ${bigheal1}]=], false)
    elseif r:condition(s, [=[(${Me.SpellReady[${bigheal2}]})&&(${Spawn[id ${nextid}].PctHPs}<=${bighealpoint})&&${Me.CurrentMana}>${Spell[${bigheal2}].Mana}&&${NoCures}!=1]=]) then
        r:assign(s, [=[nexthealspell ${bigheal2}]=], false)
    elseif r:condition(s, [=[(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.SpellReady[${healnuke1}]})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${nextid}==${tankid})&&${Me.CurrentMana}>${Spell[${healnuke1}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${healnuke1}]=], false)
    elseif r:condition(s, [=[(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.SpellReady[${healnuke2}]})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${nextid}==${tankid})&&${Me.CurrentMana}>${Spell[${healnuke2}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${healnuke2}]=], false)
    elseif r:condition(s, [=[(${Me.SpellReady[${nukeheal1}]})&&(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&${Me.CurrentMana}>${Spell[${nukeheal1}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${nukeheal1}" ${Me.XTarget[1].ID}]=])
    elseif r:condition(s, [=[(${Me.SpellReady[${nukeheal2}]})&&(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&${Me.CurrentMana}>${Spell[${nukeheal2}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${nukeheal2}" ${Me.XTarget[1].ID}]=])
    elseif r:condition(s, [=[(${Me.SpellReady[${remedyheal1}]})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&!${remedyheal1.Equal[Complete Heal]}&&${Me.CurrentMana}>${Spell[${remedyheal1}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${remedyheal1}]=], false)
    elseif r:condition(s, [=[(${Me.SpellReady[${remedyheal1}]})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&${remedyheal1.Equal[Complete Heal]}&&${Select[${Spawn[id ${nextid}].Class.ShortName},WAR,SHD,PAL]}>0&&${Me.CurrentMana}>${Spell[${remedyheal1}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${remedyheal1}]=], false)
    elseif r:condition(s, [=[(${Me.SpellReady[${remedyheal2}]})&&(${Spawn[id ${nextid}].PctHPs}<=${healpoint})&&${Me.CurrentMana}>${Spell[${remedyheal2}].Mana}]=]) then
        r:assign(s, [=[nexthealspell ${remedyheal2}]=], false)
    end
    if r:condition(s, [=[${nexthealspell.NotEqual[NULL]}]=]) then
        -- ------------Broadcast Spell--------------------
        if r:condition(s, [=[${Me.Sitting}]=]) then
            r:command(s, [=[/stand]=])
        end
        if r:condition(s, [=[${Window[SpellBookWnd].Open}]=]) then
            r:command(s, [=[/book]=])
        end
        if r:condition(s, [=[${Target.ID}!=${nextid}]=]) then
            if r:condition(s, [=[${Me.Combat}]=]) then
                r:command(s, [=[/squelch /attack off]=])
            end
            r:command(s, [=[/target id ${nextid}]=])
            r:delay(s, [=[5]=], [=[${Target.ID}==${nextid}]=])
        end
        if r:condition(s, [=[${Target.ID}!=${nextid}]=]) then
            do return nil end
        end
        r:invoke(s, [=[autocastmemorized]=], [=["${nexthealspell}"]=])
        if r:condition(s, [=[${Macro.Return.Equal[CAST_SUCCESS]} && ${acverbose}]=]) then
            r:invoke(s, [=[autonotify]=], [=["${nexthealspell} => ${groupmembertoheal}"]=])
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: BuffGroup
    -- ----------------------------------------------------------------------------
end

function M.buffgroup(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[bmember			int local 0]=])
    if r:condition(s, [=[${groupbufftimer}==0]=]) then
        r:assign(s, [=[groupbufftimer 1m]=], false)
    end
    for _i1 = r:number(s, [=[0]=]), r:number(s, [=[${Group}]=]) do
        r:set(s, [=[bmember]=], _i1)
        if r:condition(s, [=[${Group.Member[${bmember}].Distance}<100]=]) then
            r:command(s, [=[/target id ${Group.Member[${bmember}].ID}]=])
            r:delay(s, [=[5]=], [=[${Target.ID}==${Group.Member[${bmember}].ID}]=])
            r:delay(s, [=[5]=], [=[${Target.BuffsPopulated}==TRUE]=])
            if r:condition(s, [=[${Target.ID}&&${Target.BuffsPopulated}==TRUE&&!${Target.Aego.ID}&&!${Target.Skin.ID}&&!${Target.Symbol.ID}&&!${Target.Buff[${GroupBuff}].ID}&&${GroupBuffRecast}!=1&& ${Spell[${GroupBuff}].Stacks}]=]) then
                r:assign(s, [=[GroupBuffRecast 1]=], false)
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
    r:declare(s, [=[emember			int local 0]=])
    r:declare(s, [=[worsthurtid		int local 0]=])
    r:declare(s, [=[worsthp			int local 100]=])
    r:declare(s, [=[worsthurtname		string local NULL]=])
    r:declare(s, [=[nexthealspell		string local NULL]=])
    for _i2 = r:number(s, [=[1]=]), r:number(s, [=[10]=]) do
        r:set(s, [=[emember]=], _i2)
        if r:condition(s, [=[${Me.XTarget[${emember}].Type.Equal[PC]} && !${Me.XTarget[${emember}].Hovering} && ${Me.XTarget[${emember}].Type.NotEqual[Corpse]}]=]) then
            if r:condition(s, [=[${Me.XTarget[${emember}].Distance}<=200 && ${Me.XTarget[${emember}].PctHPs}<=${worsthp} && ${Me.XTarget[${emember}].PctHPs}>=1]=]) then
                r:assign(s, [=[worsthurtid ${Me.XTarget[${emember}].ID}]=], false)
                r:assign(s, [=[worsthurtname ${Me.XTarget[${emember}].Name}]=], false)
                r:assign(s, [=[worsthp ${Me.XTarget[${emember}].PctHPs}]=], false)
            end
        end
    end
    if r:condition(s, [=[${worsthurtid}>0 && ${worsthp}<=${grouphealpoint}]=]) then
        if r:condition(s, [=[(${Me.SpellReady[${patchheal2}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${patchheal2point})&&(${Me.XTarget[${worsthurtname}].PctHPs}>=1)&&${Me.XTarget}>=1&&${Me.CurrentMana}>${Spell[${patchheal2}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${patchheal2}]=], false)
        elseif r:condition(s, [=[(${Me.AltAbilityReady[Burst of Life]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${clickhealpoint})&&${ClickHealTimer}==0&&${Me.XTarget}>=1]=]) then
            r:assign(s, [=[ClickHealTimer 20]=], false)
            r:invoke(s, [=[aanow]=], [=[7689 ${worsthurtid}]=])
        elseif r:condition(s, [=[(${Me.SpellReady[${patchheal}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${patchhealpoint})&&(${Me.XTarget[${worsthurtname}].PctHPs}>=1)&&${Me.XTarget}>=1&&${Me.CurrentMana}>${Spell[${patchheal}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${patchheal}]=], false)
        elseif r:condition(s, [=[(${Me.SpellReady[${wardspell}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${bighealpoint})&&${Me.XTarget[${worsthurtname}].Type.NotEqual[Pet]}&&${Me.XTarget}>=1&&!${Target.Buff[${wardspell}].ID}&&${hottimer}==0&&${Me.CurrentMana}>${Spell[${wardspell}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${wardspell}]=], false)
            r:assign(s, [=[hottimer ${Spell[${wardspell}].Duration.TotalSeconds}*${DurationMod}*10]=], true)
        elseif r:condition(s, [=[(${Me.SpellReady[${bigheal1}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${bighealpoint})&&${Me.CurrentMana}>${Spell[${bigheal1}].Mana}&&${NoCures}!=1]=]) then
            r:assign(s, [=[nexthealspell ${bigheal1}]=], false)
        elseif r:condition(s, [=[(${Me.SpellReady[${bigheal2}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${bighealpoint})&&${Me.CurrentMana}>${Spell[${bigheal2}].Mana}&&${NoCures}!=1]=]) then
            r:assign(s, [=[nexthealspell ${bigheal2}]=], false)
        elseif r:condition(s, [=[(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.SpellReady[${healnuke1}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${worsthurtid}==${tankid})&&${Me.CurrentMana}>${Spell[${healnuke1}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${healnuke1}]=], false)
        elseif r:condition(s, [=[(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.SpellReady[${healnuke2}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${worsthurtid}==${tankid})&&${Me.CurrentMana}>${Spell[${healnuke2}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${healnuke2}]=], false)
        elseif r:condition(s, [=[(${Me.SpellReady[${nukeheal1}]})&&(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&${Me.CurrentMana}>${Spell[${nukeheal1}].Mana}]=]) then
            r:invoke(s, [=[spellqueue]=], [=["${nukeheal1}" ${Me.XTarget[1].ID}]=])
        elseif r:condition(s, [=[(${Me.SpellReady[${nukeheal2}]})&&(${Spawn[NPC los ${Me.XTarget[1].Name}].Distance}<150)&&(${Me.XTarget[1].PctHPs}<90)&&(${Me.XTarget[1].PctHPs}>10)&&${Me.PctAggro}<50&&(${Me.PctMana}>=${Manatonuke})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&${Me.CurrentMana}>${Spell[${nukeheal2}].Mana}]=]) then
            r:invoke(s, [=[spellqueue]=], [=["${nukeheal2}" ${Me.XTarget[1].ID}]=])
        elseif r:condition(s, [=[(${Me.SpellReady[${remedyheal1}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&!${remedyheal1.Equal[Complete Heal]}&&${Me.CurrentMana}>${Spell[${remedyheal1}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${remedyheal1}]=], false)
        elseif r:condition(s, [=[(${Me.SpellReady[${remedyheal1}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&${remedyheal1.Equal[Complete Heal]}&&${Select[${Me.XTarget[${worsthurtname}].Class.ShortName},WAR,SHD,PAL]}>0&&${Me.CurrentMana}>${Spell[${remedyheal1}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${remedyheal1}]=], false)
        elseif r:condition(s, [=[(${Me.SpellReady[${remedyheal2}]})&&(${Me.XTarget[${worsthurtname}].PctHPs}<=${healpoint})&&${Me.CurrentMana}>${Spell[${remedyheal2}].Mana}]=]) then
            r:assign(s, [=[nexthealspell ${remedyheal2}]=], false)
        end
        if r:condition(s, [=[${nexthealspell.NotEqual[NULL]}]=]) then
            r:invoke(s, [=[spellqueue]=], [=["${nexthealspell}" ${worsthurtid}]=])
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: HealGroup
    -- ----------------------------------------------------------------------------
end

function M.healgroup(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[petworsthurtid		int local 0]=])
    r:declare(s, [=[petworsthp 		int local 100]=])
    r:declare(s, [=[petworstname		string local NULL]=])
    r:declare(s, [=[worsthp 			int local 100]=])
    r:declare(s, [=[worsthurtid		int local 0]=])
    r:declare(s, [=[worsthurtname		string local NULL]=])
    r:declare(s, [=[gmember			int local 0]=])
    r:declare(s, [=[HurtMember     	int local 0]=])
    for _i3 = r:number(s, [=[0]=]), r:number(s, [=[${Group}]=]) do
        r:set(s, [=[gmember]=], _i3)
        if r:condition(s, [=[${Group.Member[${gmember}].ID}==${qmtarget}&&${Me.PctMana}>60&&${Group.Member[${gmember}].PctMana}<50&&${Me.AltAbilityReady[Quiet Miracle]}&&${Group}&& (!${Group.Member[${gmember}].Hovering} || ${Group.Member[${gmember}].Type.NotEqual[Corpse]})]=]) then
            r:invoke(s, [=[aanow]=], [=[135 ${Group.Member[${gmember}].ID}]=])
        end
        if r:condition(s, [=[${Group.Member[${gmember}].Distance}<=${healspellrange}&& ${Group.Member[${gmember}].PctHPs}<100 && !${Group.Member[${gmember}].Hovering} && ${Group.Member[${gmember}].Type.NotEqual[Corpse]} &&(${Group.Member[${gmember}].PctHPs}>=1)]=]) then
            if r:condition(s, [=[(${Group.Member[${gmember}].Distance}<100)&&(${Group.Member[${gmember}].PctHPs}<${grouphealpoint})&&(${Group.Member[${gmember}].PctHPs}>=1)]=]) then
                r:assign(s, [=[HurtMember ${HurtMember}+1]=], true)
            end
            if r:condition(s, [=[${Group.Member[${gmember}].PctHPs}<=${worsthp}&&((${Me.XTarget[1].PctHPs}<=99)||${Group.Member[${gmember}].Distance}<50)&&(${Group.Member[${gmember}].PctHPs}>=1)]=]) then
                r:assign(s, [=[worsthurtid ${Group.Member[${gmember}].ID}]=], false)
                r:assign(s, [=[worsthurtname ${Group.Member[${gmember}].Name}]=], false)
                r:assign(s, [=[worsthp ${Group.Member[${gmember}].PctHPs}]=], false)
            end
        end
        if r:condition(s, [=[${Group.Member[${gmember}].Pet.ID}]=]) then
            if r:condition(s, [=[${Group.Member[${gmember}].Pet.Distance}<=${healspellrange}&&(${Group.Member[${gmember}].Pet.PctHPs}<=${worsthp})&&(${Group.Member[${gmember}].Pet.PctHPs}<=${pethealpoint})&&${pethealpoint}>0&&(${petworsthp}>${grouphealpoint})&&(${worsthp}>${grouphealpoint})]=]) then
                r:assign(s, [=[petworsthurtid ${Group.Member[${gmember}].Pet.ID}]=], false)
                r:assign(s, [=[petworsthurtname ${Group.Member[${gmember}].Pet.Name}]=], false)
                r:assign(s, [=[petworsthp ${Group.Member[${gmember}].Pet.PctHPs}]=], false)
            end
        end
    end
    -- =============Main Tank Buff Check
    if r:condition(s, [=[${Target.ID}==${tankid}&&${Target.BuffsPopulated}==TRUE]=]) then
        if r:condition(s, [=[!${Spell[${Target.Buff[${DivineBuff}]}].ID}&&${DivineBuffRecast}!=1]=]) then
            r:assign(s, [=[DivineBuffRecast 1]=], false)
            r:assign(s, [=[bufftimer 10s]=], false)
        end
        if r:condition(s, [=[!${Spell[${Target.Buff[${TankBuffMatch}]}].ID}&&${TankBuffRecast}!=1]=]) then
            r:assign(s, [=[TankBuffRecast 1]=], false)
            r:assign(s, [=[bufftimer 10s]=], false)
        end
        -- A missing or stale cached Promised buff must not reset its cooldown.
        if r:condition(s, [=[!${Target.Aego.ID}&&!${Target.Skin.ID}&&!${Target.Symbol.ID}&&!${Target.Buff[${GroupBuff}].ID}&&${GroupBuffRecast}!=1]=]) then
            r:assign(s, [=[GroupBuffRecast 1]=], false)
            r:assign(s, [=[bufftimer 10s]=], false)
        end
        if r:condition(s, [=[${Spell[${Target.Buff[${DivineBuff}]}].ID}&&${DivineBuffRecast}!=0]=]) then
            r:assign(s, [=[DivineBuffRecast 0]=], false)
        end
        if r:condition(s, [=[${Spell[${Target.Buff[${TankBuffMatch}]}].ID}&&${TankBuffRecast}!=0]=]) then
            r:assign(s, [=[TankBuffRecast 0]=], false)
        end
        if r:condition(s, [=[(${Target.Aego.ID}||${Target.Skin.ID}||${Target.Symbol.ID})&&${GroupBuffRecast}!=0]=]) then
            r:assign(s, [=[GroupBuffRecast 0]=], false)
        end
    end
    -- ============Group Healing
    if r:condition(s, [=[${HurtMember}>=2&&${Me.AltAbilityReady[137]}&&${Group}]=]) then
        r:invoke(s, [=[aanow]=], [=[137 ${Me.ID}]=])
    elseif r:condition(s, [=[${HurtMember}>=2&&${Me.SpellReady[${groupfastheal}]}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${groupfastheal}" ${Me.ID}]=])
    elseif r:condition(s, [=[${HurtMember}>=2&&${Me.SpellReady[${groupheal}]}&&${NoCures}!=1]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${groupheal}" ${Me.ID}]=])
    elseif r:condition(s, [=[${Me.PctHPs}<=${grouphealpoint}]=]) then
        r:invoke(s, [=[healqueue]=], [=[${Me.ID}]=])
    elseif r:condition(s, [=[(${Group.Member[${tankname}].Distance}<=${healspellrange})&&(${Group.Member[${tankname}].PctHPs}<=${healpoint})&&${Group.Member[${tankname}].PctHPs}>=1]=]) then
        r:invoke(s, [=[healqueue]=], [=[${tankid}]=])
    elseif r:condition(s, [=[(${Group.Member[${worsthurtname}].Distance}<=${healspellrange})&& ${worsthp}<=${grouphealpoint} && ${Group.Member[${worsthurtname}].PctHPs}>=1]=]) then
        r:invoke(s, [=[healqueue]=], [=[${worsthurtid}]=])
    elseif r:condition(s, [=[(${Spawn[id ${petworsthurtid}].Distance}<=${healspellrange})&& ${petworsthp}<=${grouphealpoint} && ${Spawn[id ${petworsthurtid}].PctHPs}>=1]=]) then
        r:invoke(s, [=[healqueue]=], [=[${petworsthurtid}]=])
    elseif r:condition(s, [=[(${Me.Poisoned.ID}||${Me.Diseased.ID})&&${NoCures}!=1&& (${Me.AltAbilityReady[153]}||${Me.AltAbilityReady[41]}||${Me.AltAbilityReady[1062]}) && ${CureTimer}==0 && !${Me.Casting.ID}]=]) then
        r:invoke(s, [=[groupcure]=], [=[${Me.ID}]=])
    elseif r:condition(s, [=[${Target.Type.Equal[PC]}&&${Target.BuffsPopulated}==TRUE&&${NoCures}!=1&&(${Target.Poisoned.ID}||${Target.Diseased.ID})&& (${Me.AltAbilityReady[153]}||${Me.AltAbilityReady[41]}||${Me.AltAbilityReady[1062]}) && ${CureTimer}==0 && !${Me.Casting.ID}]=]) then
        r:invoke(s, [=[groupcure]=], [=[${Target.ID}]=])
    elseif r:condition(s, [=[${Target.Buff[Gift of Living Death].ID}&& ${CureTimer}==0 && !${Me.Casting.ID}]=]) then
        r:invoke(s, [=[singlecure]=], [=[${Target.ID}]=])
    elseif r:condition(s, [=[${usepromheals}==1 && ${PromisedTimer}==0 && ${Me.XTarget[1].ID} && ${tankid}>0 && ${Spawn[id ${tankid}].ID} && !${Spawn[id ${tankid}].Hovering} && ${Group.Member[${tankname}].Distance}<=${promhealrange} && ${Group.Member[${tankname}].PctHPs}>${healpoint} && ${Me.Gem[${promheal}]} && ${Me.SpellReady[${promheal}]} && ${Me.CurrentMana}>=${Spell[${promheal}].Mana}]=]) then
        r:invoke(s, [=[promisedheal]=], [=[]=])
    elseif r:condition(s, [=[(${DivineBuffOn}==1)&&(${DivineBuffRecast}==1)&&(!${Me.Casting.ID})&&(${Spell[${DivineBuff}].Range}>${Group.Member[${tankname}].Distance})&&(${Group.Member[${tankname}].PctHPs}>=1)&&(!${Group.Member[${tankname}].Hovering})&&(${Group.Member[${tankname}].PctHPs}>${healpoint})&&${bufftimer}==0]=]) then
        r:invoke(s, [=[divineusage]=], [=[]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: PromisedHeal - authoritative timer, never reset from the buff cache
    -- ----------------------------------------------------------------------------
end

function M.promisedheal(r, ...)
    local s = r:frame({}, ...)
    r:declare(s, [=[result string local CAST_UNKNOWN]=])
    r:declare(s, [=[buffQuery string local Me.BuffDuration[${promheal}].Raw]=])
    r:declare(s, [=[buffSource string local cache]=])
    r:declare(s, [=[remaining int local 0]=])
    r:declare(s, [=[remoteValue string local NULL]=])
    if r:condition(s, [=[${PromisedTimer}!=0]=]) then
        do return nil end
    end
    -- Query the tank's own buff window only when a new attempt is due.
    -- A received NULL means the buff is absent; no response means unknown.
    if r:condition(s, [=[${tankid}==${Me.ID}]=]) then
        r:assign(s, [=[buffSource self]=], false)
        r:assign(s, [=[remaining ${Me.BuffDuration[${promheal}].Raw}]=], false)
    elseif r:condition(s, [=[${Plugin[MQ2DanNet].IsLoaded}]=]) then
        r:command(s, [=[/dquery ${tankname} -q "${buffQuery}" -t 1s]=])
        if r:condition(s, [=[${DanNet[${tankname}].QReceived[${buffQuery}]}>0]=]) then
            r:assign(s, [=[remoteValue ${DanNet[${tankname}].Q[${buffQuery}]}]=], false)
            r:assign(s, [=[remaining ${Int[${remoteValue}]}]=], false)
            r:assign(s, [=[buffSource DanNet]=], false)
        end
    end
    -- Use the cache only if a fresh direct response was unavailable.
    if r:condition(s, [=[${buffSource.Equal[cache]}]=]) then
        if r:condition(s, [=[${Spawn[id ${tankid}].CachedBuff[${promheal}].SpellID}]=]) then
            r:assign(s, [=[remaining ${Spawn[id ${tankid}].CachedBuff[${promheal}].Duration.Raw}]=], false)
        end
    end
    if r:condition(s, [=[${remaining}>0]=]) then
        r:assign(s, [=[PromisedTimer 5s]=], false)
        if r:condition(s, [=[${remaining}>3000]=]) then
            r:assign(s, [=[PromisedTimer (${remaining}/100)+20]=], true)
        end
        r:command(s, [=[/mqlog PromisedHeal spell=${promheal} tank=${tankname} source=${buffSource} remaining_ms=${remaining} action=defer cooldown_ticks=${PromisedTimer}]=])
        do return nil end
    end
    -- A direct heal may have become urgent while waiting for the peer.
    if r:condition(s, [=[!${Spawn[id ${tankid}].ID} || ${Spawn[id ${tankid}].Hovering} || ${Spawn[id ${tankid}].PctHPs}<=${healpoint} || !${Me.XTarget[1].ID} || !${Me.SpellReady[${promheal}]}]=]) then
        r:assign(s, [=[PromisedTimer 5s]=], false)
        do return nil end
    end
    -- The cooldown remains authoritative even if the network/cache cannot confirm.
    r:assign(s, [=[PromisedTimer 5s]=], false)
    r:invoke(s, [=[spellqueue]=], [=["${promheal}" ${tankid}]=])
    r:assign(s, [=[result ${Macro.Return}]=], false)
    if r:condition(s, [=[${result.Equal[CAST_SUCCESS]} || ${result.Equal[CAST_TAKEHOLD]}]=]) then
        r:assign(s, [=[PromisedTimer 25s]=], false)
        if r:condition(s, [=[${Spell[${promheal}].MyDuration.TotalSeconds}>23]=]) then
            r:assign(s, [=[PromisedTimer (${Spell[${promheal}].MyDuration.TotalSeconds}+2)*10]=], true)
        end
    else
        r:assign(s, [=[PromisedTimer 5s]=], false)
    end
    r:command(s, [=[/mqlog PromisedHeal spell=${promheal} tank=${tankname} source=${buffSource} result=${result} cooldown_ticks=${PromisedTimer}]=])
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: MedTime
    -- ----------------------------------------------------------------------------
end

function M.medtime(r, ...)
    local s = r:frame({}, ...)
    r:command(s, [=[/doevents]=])
    if r:condition(s, [=[${Me.AltAbilityReady[Veturika's Perseverance]}&&${Me.PctMana}<=60&&${Select[${Zone.ID},344,345,202]}==0&&${Me.XTarget[1].ID}]=]) then
        r:invoke(s, [=[aanow]=], [=[798]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[Quiet Miracle]}&&${Me.PctMana}<=55&&${Select[${Zone.ID},344,345,202]}==0&&${Me.XTarget[1].ID}]=]) then
        r:invoke(s, [=[aanow]=], [=[135 ${Me.ID}]=])
    end
    if r:condition(s, [=[${FindItem[Transvergence].ID} && ${FindItem[Transvergence].Timer}==0 && ${Me.PctMana}<=50 && ${Me.XTarget[1].ID}]=]) then
        r:command(s, [=[/useitem "${FindItem[Transvergence]}"]=])
    end
    if r:condition(s, [=[${FindItem[Modulation].ID} && ${FindItem[Modulation].Timer}==0 && ${Me.PctMana}<=50 && ${Me.XTarget[1].ID}]=]) then
        r:command(s, [=[/useitem "${FindItem[Modulation]}"]=])
    end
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
    if r:condition(s, [=[${enablesit}==0&&!${Me.Mount.ID} && ${Zone.Outdoor} && ${FindItem[${mountitem}].ID} && !${Me.XTarget[1].ID} && !${MoveTo.Moving} && !${AdvPath.Following} && ${Stick.Status.Equal[OFF]} && !${Me.FeetWet} && !${Me.Invis}&&${UseMelee}!=1]=]) then
        r:invoke(s, [=[itemnow]=], [=["${mountitem}"]=])
    elseif r:condition(s, [=[${enablesit}==0&&(${Me.XTarget[1].ID} || ${Me.CombatState.Equal[DEBUFFED]})&&(${Me.AltAbilityReady[489]})&&(!${Me.Mount.ID})&&(!${Me.Buff[${Me.AltAbility[489].Spell}].ID})&&(${Spell[${Me.AltAbility[489].Spell}].Stacks})]=]) then
        r:invoke(s, [=[aanow]=], [=[489]=])
    elseif r:condition(s, [=[${enablesit}==0&&(${GoMana}==0)&&(${Me.XTarget[1].ID} || ${Me.CombatState.Equal[DEBUFFED]})&&(!${Me.Mount.ID})&&(${Me.SpellReady[${yaulpspell}]})&&(!${Me.Buff[${yaulpspell}].ID})&&(${Spell[${yaulpspell}].Stacks})]=]) then
        r:command(s, [=[/cast "${yaulpspell}"]=])
        r:delay(s, [=[2s]=], [=[!${Me.Casting.ID}]=])
    end
    do return nil end
    -- -------------------------------------------------------------------------------------
    -- SUB: Rez Check
    -- -------------------------------------------------------------------------------------
end

function M.rezcheck(r, ...)
    local safe=Tank.safeRez(r)
    if r.rezPending then Tank.tryRezAA(r,not safe);return end
    if r:condition({}, [=[${Me.Casting.ID}]=]) then return end
    if not safe and not Tank.safeCombatRez(r) then return end
    if not safe and not r:condition({}, [=[${Me.AltAbilityReady[Blessing of Resurrection]}]=]) then return end
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Select[${Zone.ID},344,345,202]}!=0]=]) then return end
    r:declare(s, [=[RezID int local]=])
    if r:condition(s, [=[${reztimer}==0&&${Alert[3].Size}>0]=]) then
        r:command(s, [=[/alert clear 3]=])
    end
    if Tank.tryRezAA(r,not safe) then return end
    if not safe then return end
    -- -Will not rez in Guild lobby - Guild Hall - Plane of Knowledge
    if r:condition(s, [=[${Spawn[pccorpse noalert 3 group radius 100 zradius 50].ID}&&(${Select[${Zone.ID},344,345,202]}==0)]=]) then
        r:assign(s, [=[RezID ${Spawn[pccorpse noalert 3 group radius 100 zradius 50].ID}]=], false)
        r:command(s, [=[/target id ${RezID}]=])
        r:delay(s, [=[5]=], [=[${Target.ID}==${RezID}]=])
        r:command(s, [=[/corpse]=])
        r:delay(s, [=[5]=], [=[${Target.Distance}<10]=])
        -- Recheck safety after the drag, which may have taken time. A
        -- learned but cooling-down AA must not block the 96% spell fallback.
        if not Tank.safeRez(r) or not r:condition(s, [=[${Target.ID}==${RezID}&&${Target.Type.Equal[Corpse]}]=]) then return end
        if r:condition(s, [=[${Me.AltAbilityReady[Blessing of Resurrection]}]=]) then
            Tank.tryRezAA(r,false)
        elseif r:condition(s, [=[(${FindItem[${epicwand}].ID}) && (${FindItem[${epicwand}].Timer}==0)]=]) then
            r:command(s, [=[/useitem "${epicwand}"]=])
            r:delay(s, [=[10s]=], [=[${FindItem[${epicwand}].Timer}!=0]=])
            if r:condition(s, [=[${FindItem[${epicwand}].Timer}!=0]=]) then
                r:command(s, [=[/alert add 3 id ${RezID}]=])
                r:assign(s, [=[reztimer 30s]=], false)
            end
        elseif r:condition(s, [=[${Me.Book[Reviviscence]}&&${Me.CurrentMana}>${Spell[Reviviscence].Mana}]=]) then
            if r:call('spellqueue','Reviviscence',r:get(s,'RezID'))=='CAST_SUCCESS' then
                r:command(s, [=[/alert add 3 id ${RezID}]=])
                r:assign(s, [=[reztimer 30s]=], false)
            end
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: BuffCheck
    -- ----------------------------------------------------------------------------
end

function M.buffcheck(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${BuffRecastTimer}!=0]=]) then
        do return nil end
    end
    r:assign(s, [=[BuffRecastTimer 3s]=], false)
    if r:condition(s, [=[!${Me.Buff[${SelfBuff}].ID} && !${Me.Casting.ID} && ${Spell[${SelfBuff}].Stacks} && ${usedruid}==0 && ${Me.Book[${SelfBuff}]} && ${Me.CurrentMana}>${Spell[${SelfBuff}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${SelfBuff}" ${Me.ID}]=])
    elseif r:condition(s, [=[!${Me.Aego.ID} && !${Me.Skin.ID} && !${Me.Symbol.ID} && ${Me.Book[${GroupBuff}]} && !${Spell[${Me.Buff[${GroupBuff}]}].ID} && ${Me.CurrentMana}>${Spell[${GroupBuff}].Mana} && ${Spell[${GroupBuff}].Stacks}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${GroupBuff}" ${Me.ID}]=])
    elseif r:condition(s, [=[${GroupBuffRecast}==1 && ${Me.Book[${GroupBuff}]} && ${bufftimer}==0 && ${Me.CurrentMana}>${Spell[${GroupBuff}].Mana} && ${Spell[${GroupBuff}].Stacks}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${GroupBuff}" ${tankid}]=])
        r:assign(s, [=[GroupBuffRecast 0]=], false)
    elseif r:condition(s, [=[${TankBuffRecast}==1 && !${Me.Casting.ID} && ${Spell[${TankBuff}].Range}>${Group.Member[${tankname}].Distance} && !${Spawn[${tankname}].Hovering} && ${Me.Book[${TankBuff}]} && ${bufftimer}==0 && ${Me.CurrentMana}>${Spell[${TankBuff}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${TankBuff}" ${tankid}]=])
        r:assign(s, [=[TankBuffRecast 0]=], false)
    elseif r:condition(s, [=[!${Me.Casting.ID} && ${Spell[${SymbolBuff}].Range}>${Spawn[${SymbolBuffRecast}].Distance} && ${Spawn[${SymbolBuffRecast}].ID} && !${Spawn[${SymbolBuffRecast}].Hovering} && ${Me.Book[${SymbolBuff}]} && ${Me.CurrentMana}>${Spell[${SymbolBuff}].Mana}&&${bufftimer}==0]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${SymbolBuff}" ${Spawn[${SymbolBuffRecast}].ID}]=])
        r:assign(s, [=[SymbolBuffRecast 0]=], false)
    elseif r:condition(s, [=[!${Me.Casting.ID} && ${Spell[${HPBuff}].Range}>${Spawn[${HPBuffRecast}].Distance} && ${Spawn[${HPBuffRecast}].ID} && !${Spawn[${HPBuffRecast}].Hovering} && ${Me.Book[${HPBuff}]} && ${Me.CurrentMana}>${Spell[${HPBuff}].Mana} && ${bufftimer}==0]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${HPBuff}" ${Spawn[${HPBuffRecast}].ID}]=])
        r:assign(s, [=[HPBuffRecast 0]=], false)
    elseif r:condition(s, [=[!${Me.Casting.ID} && ${Spell[${TankBuff}].Range}>${Spawn[${ShiningBuffRecast}].Distance} && ${Spawn[${ShiningBuffRecast}].ID} && !${Spawn[${ShiningBuffRecast}].Hovering} && ${Me.Book[${TankBuff}]} && ${Me.CurrentMana}>${Spell[${TankBuff}].Mana} && ${bufftimer}==0]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${TankBuff}" ${Spawn[${ShiningBuffRecast}].ID}]=])
        r:assign(s, [=[ShiningBuffRecast 0]=], false)
    elseif r:condition(s, [=[${DivineBuffOn}==1 && ${DivineBuffRecast}==1 && !${Me.Casting.ID} && ${Spell[${DivineBuff}].Range}>${Group.Member[${tankname}].Distance} && ${Group.Member[${tankname}].PctHPs}>=1 && !${Group.Member[${tankname}].Hovering} && ${Me.Book[${DivineBuff}]} && ${bufftimer}==0 && ${Me.CurrentMana}>${Spell[${DivineBuff}].Mana}]=]) then
        r:invoke(s, [=[divineusage]=], [=[]=])
        r:assign(s, [=[DivineBuffRecast 0]=], false)
    elseif r:condition(s, [=[${Bool[${aurabuff1}]} && (!${Me.Casting.ID}) && !${Me.Aura[1].Name.Find[${cleanaura1}]} && !${Me.Aura[2].Name.Find[${cleanaura1}]}&&${Me.Book[${aurabuff1}]}&&${Me.CurrentMana}>${Spell[${aurabuff1}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${aurabuff1}" ${Me.ID}]=])
    elseif r:condition(s, [=[${Bool[${aurabuff2}]} && (!${Me.Casting.ID}) && !${Me.Aura[1].Name.Find[${cleanaura2}]} && !${Me.Aura[2].Name.Find[${cleanaura2}]}&&${Me.Book[${aurabuff2}]}&&${Me.CurrentMana}>${Spell[${aurabuff2}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${aurabuff2}" ${Me.ID}]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DA Logic
    -- ----------------------------------------------------------------------------
end

function M.dalogic(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Me.Song["Touch of the Divine"].ID}]=]) then
        r:command(s, [=[/echo Touch of the Divine detected!]=])
        r:command(s, [=[/removebuff Touch of the Divine]=])
        r:delay(s, [=[5]=], [=[!${Me.Song["Touch of the Divine"].ID}]=])
    end
    if r:condition(s, [=[${Me.AltAbilityReady[Divine Peace]}]=]) then
        r:invoke(s, [=[aanow]=], [=[464]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[Sanctuary]}]=]) then
        r:invoke(s, [=[aanow]=], [=[396]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[Silent Casting]}]=]) then
        r:invoke(s, [=[aanow]=], [=[494]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Aggro Check
    -- ----------------------------------------------------------------------------
end

function M.aggrocheck(r, ...)
    local s = r:frame({}, ...)
    if r:condition(s, [=[${Me.AltAbilityReady[Divine Peace]}]=]) then
        r:invoke(s, [=[aanow]=], [=[464]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[Sanctuary]}]=]) then
        r:invoke(s, [=[aanow]=], [=[396]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[Silent Casting]}]=]) then
        r:invoke(s, [=[aanow]=], [=[494]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Misc Events
    -- ----------------------------------------------------------------------------
end

function M.event_gomana(r, ...)
    local s = r:frame({}, ...)
    r:assign(s, [=[GoMana 1]=], false)
    r:command(s, [=[/timed 180 /varset GoMana 0]=])
    r:invoke(s, [=[healgroup]=], [=[]=])
    do return nil end
end

function M.event_gomoff(r, ...)
    local s = r:frame({}, ...)
    r:assign(s, [=[GoMana 0]=], false)
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Symbol - HP Buff Single use
    -- ----------------------------------------------------------------------------
end

function M.event_chat(r, ...)
    local s = r:frame({{[=[ChatType]=], [=[string]=]}, {[=[ChatSender]=], [=[string]=]}, {[=[ChatText]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${Spawn[pc ${ChatSender}].ID}&&${ChatType.Equal[tell]}]=]) then
        r:command(s, [=[/mqlog ${ChatSender} -- ${ChatText}]=])
    end
    if r:condition(s, [=[${Spawn[${ChatSender}].ID}]=]) then
        if r:condition(s, [=[${Select[${ChatText},symbol,Symbol,SYMBOL]} && (${Spawn[${ChatSender}].Distance}<100)]=]) then
            r:assign(s, [=[SymbolBuffRecast ${Spawn[${ChatSender}].ID}]=], false)
        end
        if r:condition(s, [=[${Select[${ChatText},hpbuff,HPBuff,HPBUFF,HpBuff,Hpbuff,HPbuff]} && (${Spawn[${ChatSender}].Distance}<100)]=]) then
            r:assign(s, [=[HPBuffRecast ${Spawn[${ChatSender}].ID}]=], false)
        end
        if r:condition(s, [=[${Select[${ChatText},Shining,shining]} && (${Spawn[${ChatSender}].Distance}<100)]=]) then
            r:assign(s, [=[ShiningBuffRecast ${Spawn[${ChatSender}].ID}]=], false)
        end
        if r:condition(s, [=[${Select[${ChatText},Cure,cure,CURE]} && (${Spawn[${ChatSender}].Distance}<200)]=]) then
            r:invoke(s, [=[singlecure]=], [=[${Spawn[${ChatSender}].ID}]=])
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: SingleCure
    -- ----------------------------------------------------------------------------
end

function M.singlecure(r, ...)
    local s = r:frame({{[=[cureid]=], [=[int]=]}}, ...)
    r:assign(s, [=[CureTimer 10s]=], false)
    if r:condition(s, [=[(${Me.SpellReady[${bigheal1}]})&&${Me.CurrentMana}>${Spell[${bigheal1}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${bigheal1}" ${cureid}]=])
    elseif r:condition(s, [=[(${Me.SpellReady[${bigheal2}]})&&${Me.CurrentMana}>${Spell[${bigheal2}].Mana}]=]) then
        r:invoke(s, [=[spellqueue]=], [=["${bigheal2}" ${cureid}]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[41]}&&!${Me.Casting.ID}]=]) then
        r:invoke(s, [=[aanow]=], [=[41 ${cureid}]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: GroupCure
    -- ----------------------------------------------------------------------------
end

function M.groupcure(r, ...)
    local s = r:frame({{[=[cureid]=], [=[int]=]}}, ...)
    r:assign(s, [=[CureTimer 10s]=], false)
    if r:condition(s, [=[${Me.AltAbilityReady[153]}]=]) then
        r:invoke(s, [=[aanow]=], [=[153 ${cureid}]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[1062]}]=]) then
        r:invoke(s, [=[aanow]=], [=[1062 ${cureid}]=])
    elseif r:condition(s, [=[${Me.AltAbilityReady[41]}&&!${Me.Casting.ID}]=]) then
        r:invoke(s, [=[aanow]=], [=[41 ${cureid}]=])
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: DivineUsage
    -- ----------------------------------------------------------------------------
end

function M.divineusage(r, ...)
    local s = r:frame({}, ...)
    r:assign(s, [=[Emeralds ${FindItem[=Emerald].StackCount}]=], false)
    r:assign(s, [=[Pearls ${FindItem[=Pearl].StackCount}]=], false)
    if r:condition(s, [=[(${Emeralds}<2&&${DivineBuff.NotEqual[Death Pact]})||(${DivineBuff.Equal[Death Pact]}&&${Pearls}<2)]=]) then
        r:command(s, [=[/echo Unable to cast ${DivineBuff} No reagent disabling Divine Casting]=])
        r:assign(s, [=[DivineBuffOn 0]=], false)
        r:assign(s, [=[changetoini 1]=], false)
    else
        r:invoke(s, [=[spellqueue]=], [=["${DivineBuff}" ${tankid}]=])
        if r:condition(s, [=[(${Macro.Return.Equal[CAST_SUCCESS]})||(${Macro.Return.Equal[CAST_TAKEHOLD]})]=]) then
            r:assign(s, [=[DivineBuffRecast 0]=], false)
        end
    end
    do return nil end
    -- ----------------------------------------------------------------------------
    -- SUB: Buff Event
    -- ----------------------------------------------------------------------------
end

function M.event_buff(r, ...)
    local s = r:frame({{[=[line]=], [=[string]=]}, {[=[Mybuff]=], [=[string]=]}}, ...)
    if r:condition(s, [=[${Mybuff.Equal[${TankBuffMatch}]}]=]) then
        r:assign(s, [=[TankBuffRecast 1]=], false)
    end
    if r:condition(s, [=[${Mybuff.Equal[${DivineBuff}]}]=]) then
        r:assign(s, [=[DivineBuffRecast 1]=], false)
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
