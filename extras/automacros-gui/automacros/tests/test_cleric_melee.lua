return function(setup,mock,eq)
    local Melee=require('automacros.cleric_melee')
    local Tank=require('automacros.tank')
    local Coord=require('automacros.coordination')
    local Buffs=require('automacros.buffs')
    local Cast=require('automacros.cast')
    local saved=mock.values
    mock.values={}
    local r=setup('clr')
    local safe={
        ['Me.ID']='1',['Me.PctHPs']='100',['Me.PctMana']='100',['Me.CurrentMana']='50000',
        ['Me.Standing']='TRUE',['Me.Combat']='FALSE',['Me.Casting.ID']='0',
        ['Me.XTarget']='1',['Me.XTargetSlots']='13',['Me.XTarget[4].ID']='500',
        ['Me.XTarget[4].TargetType']='Auto Hater',['Group.Members']='1',
        ['Group.Member[1].ID']='123',['Group.Member[1].PctHPs']='100',
        ['Spawn[id 123].Type']='PC',['Spawn[id 123].PctHPs']='100',
        ['Spawn[id 500].Type']='NPC',['Spawn[id 500].PctHPs']='70',
        ['Spawn[id 500].Distance']='15',['Spawn[id 500].Distance3D']='15',
        ['Spawn[id 500].TargetOfTarget.ID']='123',['Spawn[id 500].LineOfSight']='TRUE',
        ['Spawn[id 500].Targetable']='TRUE',['Spawn[id 500].Heading.Degrees']='0',
        ['Spawn[id 500].HeadingTo.Degrees']='0',['Target.ID']='500',['Target.MaxRangeTo']='20',
        ['Me.Inventory[mainhand].Damage']='314',['Me.Inventory[mainhand].ID']='124361',
        ['Me.Inventory[mainhand].Name']='Hammer of Penance',['Me.Inventory[mainhand].NoRent']='TRUE',['Zone.ID']='815',
    }
    local protection,remote,stacks=Tank.protectionSafe,Coord.remote,Buffs.selfStacks
    Tank.protectionSafe=function() return true end
    Coord.remote=function() return 500 end
    Buffs.selfStacks=function() return true end
    local function reset()
        mock.values={};for k,v in pairs(safe) do mock.values[k]=v end
        r.clericMelee=nil;r.clericDPSCast=nil
        r.clericHealingLocked=nil;r.clericHealingReason=nil
        r:set({},'UseMelee',1);r:set({},'ReturnToCamp',0);r:set({},'tankid',123)
        r:set({},'yaulpspell','NULL')
    end
    local function issued(before,line)
        for i=before+1,#mock.commands do if mock.commands[i]==line then return true end end
        return false
    end
    reset()
    local before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'melee starts behind a safe tank-controlled mob')
    assert(issued(before,'/face fast id 500'),'face the melee target')
    reset();mock.values['Zone.ID']='829'
    mock.values['Plugin[MQ2SpawnMaster].IsLoaded']='TRUE';mock.values['SpawnMaster']='TRUE'
    mock.values['SpawnMaster.Search']='10';mock.values['Spawn[id 500].ID']='500'
    mock.values['SpawnMaster.HasSpawn[500]']='FALSE'
    mock.values['Spawn[id 500].CleanName']='Sergeant Voldeyen';mock.values['Spawn[id 500].Named']='TRUE'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'capitalized Kael trash can engage with the summoned hammer')
    reset();mock.values['Zone.ID']='829'
    mock.values['Plugin[MQ2SpawnMaster].IsLoaded']='TRUE';mock.values['SpawnMaster']='TRUE'
    mock.values['SpawnMaster.Search']='10';mock.values['Spawn[id 500].ID']='500'
    mock.values['SpawnMaster.HasSpawn[500]']='TRUE'
    mock.values['Spawn[id 500].CleanName']='Black Fang';mock.values['Spawn[id 500].Named']='FALSE'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'SpawnMaster rare classification still blocks cleric melee')
    reset();r.clericMelee={id=500,attack=true,stick=true}
    mock.values['Me.Inventory[mainhand].ID']='999999'
    mock.values['Me.Inventory[mainhand].Name']='Grey Dawn';mock.values['Me.Inventory[mainhand].NoRent']='FALSE'
    before=#mock.commands;Melee.guard(r);Melee.tick(r)
    assert(issued(before,'/squelch /attack off') and issued(before,'/stick off'),'swapping to Grey Dawn stops owned melee immediately')
    assert(not issued(before,'/squelch /attack on'),'ordinary weapon never reengages Auto Melee')
    assert(r.clericMeleeStatus:find('summoned-hammer-required',1,true),'hammer gate is visible')
    reset();r.clericMelee={id=500,attack=true};r.clericDPSCast=true
    mock.values['Me.Casting.ID']='99';mock.values['Me.Inventory[mainhand].Name']='Grey Dawn'
    mock.values['Me.Inventory[mainhand].NoRent']='FALSE'
    before=#mock.commands
    eq(r:waitCast(1000),'CAST_INTERRUPTED','weapon swap is noticed during optional casting')
    assert(issued(before,'/squelch /attack off'),'non-summoned weapon cannot keep swinging during cast wait')
    r.clericDPSCast=nil
    reset();mock.values['Me.Inventory[mainhand].Name']='Hammer of Penance';mock.values['Me.Inventory[mainhand].ID']='999999'
    eq(Melee.summonedHammer(r),false,'temporary hammer-like name alone cannot bypass item verification')
    mock.values['Me.Book[Hammer of Test]']='10';r.catalogKnown={book={['Hammer of Test']=10}}
    mock.values['Spell[Hammer of Test].NumEffects']='1'
    mock.values['Spell[Hammer of Test].Attrib[1]']='32';mock.values['Spell[Hammer of Test].Base[1]']='999999'
    eq(Melee.summonedHammer(r),true,'learned create-item output recognizes other summoned hammer lines')
    mock.values['Spell[Hammer of Test].Attrib[1]']='71'
    eq(Melee.summonedHammer(r),false,'summoned pet hammer spell cannot authorize an unrelated weapon')
    r.catalogKnown=nil
    reset();r.catalogKnown=nil
    mock.values['Me.Inventory[mainhand].ID']='150403'
    mock.values['Me.Inventory[mainhand].Name']='Hammer of Obliteration II'
    mock.values['Me.Book[Hammer of Obliteration Rk. II]']='10'
    mock.values['Spell[Hammer of Obliteration Rk. II].NumEffects']='1'
    mock.values['Spell[Hammer of Obliteration Rk. II].Attrib[1]']='32'
    mock.values['Spell[Hammer of Obliteration Rk. II].Base[1]']='150403'
    eq(Melee.summonedHammer(r),true,'Obliteration II is verified before any idle catalog scan')
    mock.values['Spell[Hammer of Obliteration Rk. II].Base[1]']='150404'
    eq(Melee.summonedHammer(r),false,'matching spell name without matching item ID is rejected')
    for _,change in ipairs({
        {'Me.PctHPs','80'},{'Spawn[id 123].PctHPs','80'},{'Group.Member[1].PctHPs','80'},
        {'Me.PctAggro','50'},{'Spawn[id 500].Named','TRUE'},{'Me.Invis','TRUE'},
        {'Spawn[id 500].TargetOfTarget.ID','1'},{'Spawn[id 500].Distance3D','50'},
        {'Spawn[id 500].LineOfSight','FALSE'},{'Me.PctMana','20'},
        {'Spawn[id 500].HeadingTo.Degrees','180'},
        {'Navigation.Active','TRUE'},{'AdvPath.Following','TRUE'},
        {'Group.Member[1].Hovering','TRUE'},{'Spawn[id 500].Dead','TRUE'}
    }) do
        reset();r.clericMelee={id=500,attack=true,stick=true}
        mock.values[change[1]]=change[2]
        before=#mock.commands;Melee.guard(r);Melee.tick(r)
        assert(issued(before,'/squelch /attack off'),'unsafe state drops autoattack: '..change[1])
        assert(issued(before,'/stick off'),'unsafe state drops movement: '..change[1])
        assert(not issued(before,'/squelch /attack on'),'unsafe state cannot reengage: '..change[1])
    end
    reset();r:set({},'UseMelee',0)
    before=#mock.commands;Melee.tick(r);eq(#mock.commands,before,'disabled mode leaves manual actions alone')
    reset();r.clericMelee={id=500,attack=true,stick=true};r:set({},'UseMelee',0)
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/squelch /attack off') and issued(before,'/stick off'),'toggle off releases owned actions')
    reset();mock.values['Spawn[id 500].HeadingTo.Degrees']='180'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'never attack from frontal position')
    local positioned=false
    for i=before+1,#mock.commands do if mock.commands[i]:find(' behind moveback loose',1,true) then positioned=true end end
    assert(positioned,'request behind positioning with native stick')
    -- Real stick takes multiple pulses to settle. Reaching safe rear range
    -- must enable swings before waiting for asynchronous movement stop.
    mock.values['Me.Moving']='TRUE';mock.values['Spawn[id 500].HeadingTo.Degrees']='0'
    before=#mock.commands;Melee.guard(r);Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'owned stick movement does not starve autoattack in safe rear range')
    assert(issued(before,'/stick off'),'safe rear arrival stops positioning before optional spells')
    assert(r.clericMelee.settleUntil>mock.time,'owned movement gets a bounded settling window')
    mock.values['Me.Combat']='TRUE'
    before=#mock.commands;Melee.guard(r);Melee.tick(r)
    assert(not issued(before,'/squelch /attack off'),'next moving pulse does not cancel safe owned melee')
    r:command({},'/target id 123')
    assert(issued(before,'/squelch /attack off'),'a heal retarget still releases moving melee immediately')
    eq(r.clericMelee.settleUntil,nil,'heal retarget releases the settling window')
    reset();r.clericMelee={id=500,attack=true,settleUntil=mock.time-1}
    mock.values['Me.Moving']='TRUE';mock.values['Me.Combat']='TRUE'
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/squelch /attack off'),'continued movement after the settling deadline returns control to the player')
    reset();mock.values['Me.Moving']='TRUE'
    before=#mock.commands;Melee.tick(r);eq(#mock.commands,before,'manual movement is not commandeered')
    reset();mock.values['Target.ID']='123'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /target id 500'),'request authoritative target')
    assert(not issued(before,'/squelch /attack on'),'target confirmation precedes attack')
    -- The cleric commonly still has the tank selected after healing. NPC
    -- target-of-target can be unknown until we acquire the NPC itself.
    reset();mock.values['Target.ID']='123';mock.values['Spawn[id 500].TargetOfTarget.ID']='0'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /target id 500'),'unknown victim does not deadlock NPC acquisition')
    assert(not issued(before,'/squelch /attack on'),'acquisition alone cannot start DPS')
    mock.values['Target.ID']='500'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'unknown selected victim still blocks damage')
    assert(r.clericMeleeStatus:find('waiting-for-tank-target',1,true),'missing target data is visible in diagnostics')
    mock.values['Spawn[id 500].TargetOfTarget.ID']='123'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'confirmation of tank ownership resumes engagement')
    reset();mock.values['Spawn[id 500].TargetOfTarget.ID']='0'
    mock.values['Me.TargetOfTarget.ID']='123'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'native player HoTT confirms selected mob despite empty spawn victim cache')
    reset();mock.values['Spawn[id 500].TargetOfTarget.ID']='0'
    mock.values['Target.AggroHolder.ID']='123'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'selected target aggro-holder confirms tank control')
    reset();mock.values['Spawn[id 500].TargetOfTarget.ID']='123'
    mock.values['Me.TargetOfTarget.ID']='1'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'live HoTT showing cleric under attack overrides stale spawn cache')
    reset();mock.values['Spawn[id 123].PctHPs']='86';mock.values['Group.Member[1].PctHPs']='86'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'tank roster entry uses tank margin instead of unrelated ally 90 percent gate')
    reset();mock.values['Spawn[id 123].PctHPs']='90'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'routine tank chip damage above healing margin does not starve melee')
    r:set({},'healpoint',90)
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/squelch /attack off'),'custom healing threshold still preempts melee')
    r:set({},'healpoint',80)

    reset();r.clericMelee={id=500,attack=true,stick=true}
    before=#mock.commands;r:command({},'/target id 123')
    assert(issued(before,'/squelch /attack off') and issued(before,'/stick off'),'healing retarget releases melee immediately')
    reset();mock.values['Me.Mount.ID']='10'
    local mount=r:get({},'mountitem')
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/dismount'),'mounted cleric dismounts before melee')
    eq(r:get({},'mountitem'),mount,'saved mount choice retained')
    reset();r:set({},'ReturnToCamp',1);r:set({},'AutoCampZone',815)
    r:set({},'AutoCampY',0);r:set({},'AutoCampX',0);r:set({},'AutoCampZ',0);r:set({},'AutoCampRadius',30)
    mock.values['Me.Y']='0';mock.values['Me.X']='0';mock.values['Me.Z']='0'
    mock.values['Spawn[id 500].Y']='40';mock.values['Spawn[id 500].X']='0';mock.values['Spawn[id 500].Z']='0'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'camp boundary prevents pursuit')
    reset();Coord.remote=function() return 0 end
    before=#mock.commands;Melee.tick(r);eq(#mock.commands,before,'pending Kill Last owner does not fall back')
    Coord.remote=function() return 500 end

    -- Keep proc swings active across safe stationary casts and harmless
    -- positioning jitter; heals that retarget still release everything.
    reset();mock.values['Me.Combat']='TRUE';r.clericMelee={id=500,attack=true}
    before=#mock.commands;r:command({},'/cast 8');r:command({},'/squelch /alt act 489')
    assert(not issued(before,'/squelch /attack off'),'stationary self upkeep does not reset melee')
    eq(r.clericMelee.attack,true,'cast hook preserves attack ownership for later safety stops')
    before=#mock.commands;r:command({},'/target id 123')
    assert(issued(before,'/squelch /attack off'),'healing retarget always takes priority over proc uptime')
    reset();r.clericMelee={id=500,attack=true};mock.values['Me.Combat']='TRUE'
    mock.values['Spawn[id 500].HeadingTo.Degrees']='70'
    mock.values['Spawn[id 500].Distance3D']='18.5'
    before=#mock.commands;Melee.guard(r);Melee.tick(r)
    assert(not issued(before,'/squelch /attack off'),'rear/range hysteresis avoids unnecessary attack resets')
    eq(r.clericMelee.attack,true,'small rear movement keeps proc swings active')
    mock.values['Spawn[id 500].HeadingTo.Degrees']='100'
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/squelch /attack off'),'crossing into frontal half still stops damage')
    reset();mock.values['Me.PctHPs']='92';mock.values['Group.Member[1].ID']='124'
    mock.values['Group.Member[1].PctHPs']='86'
    eq(Melee.meleeSafe(r),true,'minor scratches permit low-risk swings')
    eq(Melee.healthy(r),false,'optional spells still require the stricter healing margin')
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'minor chip damage no longer starves melee')
    reset();mock.values['Me.Combat']='TRUE';r.clericMelee={id=500,attack=true,stick=true}
    mock.values['Me.Moving']='TRUE'
    before=#mock.commands;r:command({},'/cast 8')
    assert(issued(before,'/stick off') and issued(before,'/squelch /attack off'),'moving cast still stops owned movement and damage')
    reset();mock.values['Me.Combat']='TRUE';r.clericMelee={id=500,attack=true}
    mock.values['Me.AltAbility[489].ID']='489';mock.values['Me.AltAbility[489].Spell.Name']='Yaulp XVIII'
    mock.values['Me.AltAbilityReady[489]']='TRUE'
    local upkeepAA=Cast.aa;Cast.aa=function() return 'CAST_SUCCESS' end
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack off'),'actual AA upkeep path retains safe stationary swings')
    eq(r.clericMelee.attack,true,'AA path retains ownership')
    Cast.aa=upkeepAA

    reset();r:set({},'yaulpspell','Yaulp XVIII')
    mock.values['Me.Gem[Yaulp XVIII]']='8';mock.values['Me.SpellReady[Yaulp XVIII]']='TRUE'
    local afterHeal=r.funcs.autocastmemorized;local extraCasts=0
    r.funcs.autocastmemorized=function() extraCasts=extraCasts+1 end
    before=#mock.commands;Melee.tick(r,true)
    assert(issued(before,'/squelch /attack on'),'completed heal pass can resume stationary rear swings')
    eq(extraCasts,0,'post-heal resumption never requests a second spell')
    reset();mock.values['Target.ID']='123'
    before=#mock.commands;Melee.tick(r,true)
    assert(issued(before,'/squelch /target id 500'),'completed heal pass promptly reacquires NPC')
    assert(not issued(before,'/squelch /attack on'),'reacquisition waits for client confirmation before attacking')
    reset();mock.values['Target.ID']='123';mock.values['Me.Casting.ID']='99'
    before=#mock.commands;Melee.afterHeal(r)
    eq(#mock.commands,before,'active heal cast retains its tank target')
    reset();mock.values['Target.ID']='123';mock.values['Spawn[id 123].PctHPs']='83'
    mock.values['Group.Member[1].PctHPs']='83'
    before=#mock.commands;Melee.afterHeal(r)
    assert(issued(before,'/squelch /target id 500'),'healing handoff is independent of the stricter swing health margin')
    assert(not issued(before,'/squelch /attack on'),'handoff alone never bypasses DPS safety gates')
    reset();mock.values['Target.ID']='123';mock.values['Spawn[id 123].PctHPs']='30'
    before=#mock.commands;Melee.afterHeal(r)
    eq(#mock.commands,before,'critical tank retains heal target until the healing lock clears')
    reset();mock.values['Target.ID']='123';Coord.remote=function() return 0 end
    before=#mock.commands;Melee.afterHeal(r)
    eq(#mock.commands,before,'healing handoff respects a shared kill-target hold')
    Coord.remote=function() return 500 end
    reset();mock.values['Spawn[id 500].HeadingTo.Degrees']='180'
    before=#mock.commands;Melee.tick(r,true)
    eq(#mock.commands,before,'post-heal resumption never starts rear-position movement')
    r.funcs.autocastmemorized=afterHeal

    -- Yaulp runs at full mana, is paced, and does not recast an existing buff.
    reset();r:set({},'yaulpspell','Yaulp XVIII')
    mock.values['Me.Gem[Yaulp XVIII]']='8';mock.values['Me.SpellReady[Yaulp XVIII]']='TRUE'
    local auto=r.funcs.autocastmemorized
    local spells={}
    r.funcs.autocastmemorized=function(_,spell) spells[#spells+1]=spell end
    Melee.tick(r);eq(spells[#spells],'Yaulp XVIII','maintain Yaulp at full mana')
    mock.values['Me.Buff[Yaulp XVIII].ID']='99'
    local count=#spells;mock.time=mock.time+6000;Melee.tick(r);eq(#spells,count,'existing Yaulp is retained')
    r:set({},'nukeheal1','Contravention')
    mock.values['Me.Gem[Contravention]']='9';mock.values['Me.SpellReady[Contravention]']='TRUE'
    mock.values['Spell[Contravention].TargetType']='Single';mock.values['Spell[Contravention].Mana']='100'
    Melee.tick(r);eq(spells[#spells],'Contravention','memorized single-target damage is supplemental')
    r.funcs.autocastmemorized=auto
    -- Stopping stick is asynchronous. Neither Yaulp path may spend its
    -- retry interval until a subsequent pass confirms that movement ended.
    reset();r:set({},'yaulpspell','Yaulp XVIII')
    mock.values['Me.Gem[Yaulp XVIII]']='8';mock.values['Me.SpellReady[Yaulp XVIII]']='TRUE'
    mock.values['Me.Moving']='TRUE';r.clericMelee={id=500,stick=true}
    local attempts=0;local originalSpell=r.funcs.autocastmemorized
    r.funcs.autocastmemorized=function() attempts=attempts+1 end
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/stick off'),'Yaulp transition first stops owned movement')
    eq(attempts,0,'spell Yaulp waits for movement confirmation')
    eq(r.clericMelee.yaulpAt,nil,'no Yaulp retry is consumed while still moving')
    mock.values['Me.Moving']='FALSE';Melee.tick(r)
    eq(attempts,1,'spell Yaulp starts after movement is confirmed stopped')
    r.funcs.autocastmemorized=originalSpell

    reset();mock.values['Me.Moving']='TRUE';r.clericMelee={id=500,stick=true}
    mock.values['Me.AltAbility[489].ID']='489'
    mock.values['Me.AltAbility[489].Spell.Name']='Yaulp XVIII'
    mock.values['Me.AltAbilityReady[489]']='TRUE'
    local originalAA=Cast.aa;local aaAttempts=0
    Cast.aa=function() aaAttempts=aaAttempts+1 end
    Melee.tick(r);eq(aaAttempts,0,'AA Yaulp also waits while moving')
    mock.values['Me.Moving']='FALSE';Melee.tick(r)
    eq(aaAttempts,1,'AA Yaulp resumes after movement stops')
    Cast.aa=originalAA

    -- AA Yaulping is a wrapper: compare the actual highest-learned trigger,
    -- including ranks, rather than assuming the AA is always the better buff.
    reset()
    local Catalog=require('automacros.ability_catalog')
    mock.values['Me.Level']='125';mock.values['Me.Book[Yaulp XVIII Rk. II]']='1'
    mock.values['Me.AltAbility[489].ID']='489'
    mock.values['Me.AltAbility[489].Spell.Name']='Yaulping VII'
    mock.values['Spell[Yaulping VII].Trigger[1].Name']='Yaulp XV Rk. III'
    local chosen,viaAA=Catalog.chooseYaulp(r)
    eq(chosen,'Yaulp XVIII Rk. II','newer learned spell beats older AA buff')
    eq(viaAA,false,'do not force AA when spell is stronger')
    Catalog.select(r,'clr','yaulpspell')
    eq(r:get({},'yaulpspell'),'Yaulp XVIII Rk. II','catalog retains spell for setup even when AA is owned')
    mock.values['Spell[Yaulping VII].Trigger[1].Name']='Yaulp XVIII Rk. II'
    chosen,viaAA=Catalog.chooseYaulp(r)
    eq(viaAA,true,'AA is preferred when it casts the same best buff')
    mock.values['Me.Book[Yaulp XVIII Rk. III]']='2'
    chosen,viaAA=Catalog.chooseYaulp(r)
    eq(chosen,'Yaulp XVIII Rk. III','higher rank within a family wins')
    eq(viaAA,false,'stronger spell rank beats lower AA effect')
    mock.values['Spell[Yaulping VII].Trigger[1].Name']='Yaulp XVIII Rk. III'
    mock.values['Me.Buff[Yaulp XVIII Rk. III].ID']='99'
    mock.values['Me.AltAbilityReady[489]']='TRUE'
    local savedAA=Cast.aa;local repeated=0
    Cast.aa=function() repeated=repeated+1 end
    Melee.tick(r);mock.time=mock.time+6000;Melee.tick(r)
    eq(repeated,0,'lasting Yaulp trigger buff prevents redundant wrapper-AA requests')
    Cast.aa=savedAA

    -- Existing cast wait preempts an optional DPS spell for group healing.
    reset();r.clericDPSCast=true;mock.values['Me.Casting.ID']='99';mock.values['Group.Member[1].PctHPs']='70'
    before=#mock.commands
    eq(r:waitCast(1000),'CAST_INTERRUPTED','healing pressure interrupts supplemental spell')
    assert(issued(before,'/stopcast'),'interrupt optional DPS cast for healing')
    r.clericDPSCast=nil

    reset();mock.values['Melee.Enable']='TRUE'
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/melee off'),'native melee controller suspended while mode enabled')
    mock.values['Melee.Enable']='FALSE';r:set({},'UseMelee',0)
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/melee on'),'previous controller setting restored on disable')
    reset();mock.values['Me.Sitting']='TRUE'
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/stand'),'stand before healing with sparse combat slots')
    reset();mock.values['Me.PctMana']='70';r:set({},'enablesit',0)
    before=#mock.commands;r:call('medtime')
    assert(not issued(before,'/sit'),'sparse XTarget combat never causes meditation sitting')
    eq(r:get({},'enablesit'),0,'combat meditation disabled without losing mana support')
    reset();mock.values['Me.XTarget[4].ID']='123';mock.values['Me.XTarget[4].TargetType']='Group Tank'
    eq(Melee.inCombat(),false,'friendly group-PC pin is not combat')
    mock.values['Me.XTarget[4].ID']='500';mock.values['Me.XTarget[4].TargetType']='Current Target'
    eq(Melee.inCombat(),false,'unengaged NPC pin is not combat')
    mock.values['Spawn[id 500].Aggressive']='TRUE';mock.values['Spawn[id 500].Distance']='200'
    eq(Melee.inCombat(),true,'manual NPC attacking the tank blocks downtime beyond melee range')
    mock.values['Spawn[id 500].TargetOfTarget.ID']='999'
    eq(Melee.inCombat(),false,'manual NPC fighting outsiders does not block downtime')
    mock.values['Me.XTarget[4].TargetType']='Auto Hater'
    eq(Melee.inCombat(),true,'distant auto-hater still blocks downtime actions')
    mock.values['Spawn[id 500].Type']='NULL'
    eq(Melee.inCombat(),true,'unresolved auto-hater conservatively blocks downtime')
    mock.values['Spawn[id 500].Type']='Corpse'
    eq(Melee.inCombat(),false,'corpse pin is not combat')
    mock.values['Me.CombatState']='COMBAT'
    eq(Melee.inCombat(),true,'native combat state independently blocks downtime')

    reset();mock.values['Me.XTarget[4].ID']='123';mock.values['Me.XTarget[4].TargetType']='Group Tank'
    mock.values['Me.PctMana']='70';mock.values['Me.MaxMana']='10000'
    mock.values['Me.Standing']='TRUE';mock.values['Me.Moving']='FALSE';mock.values['Me.CombatState']='RESTING'
    mock.values['Me.PctEndurance']='100';r:set({},'enablesit',0);r:set({},'sittimer',0)
    before=#mock.commands;r:call('medtime');r:call('medtime')
    assert(issued(before,'/sit'),'friendly pin allows idle mana recovery')
    mock.values['Me.Sitting']='TRUE'
    before=#mock.commands;Melee.guard(r)
    assert(not issued(before,'/stand'),'friendly pin does not force the cleric to stand')

    local G=require('automacros.gui')
    r.gui=G.new(r,'clr');r.gui.ready=true
    r:set({},'UseMelee',0);r.gui:apply('UseMelee',true)
    eq(r:get({},'UseMelee'),1,'cleric GUI enables mode')
    eq(mock.ini['General/UseMelee'],'1','mode is persisted through existing INI setting')
    r.gui:apply('UseMelee',false)
    eq(mock.ini['General/UseMelee'],'0','GUI disables and persists mode')

    -- Exercise the actual cleric main loop: all healing paths run before
    -- supplemental DPS, and any cast request consumes this pass.
    reset()
    local Survival=require('automacros.cleric_survival')
    local Catalog=require('automacros.ability_catalog')
    local critical,support,refresh,priority,puller,tick=
        Survival.critical,Survival.support,Catalog.refresh,Tank.priorityHeal,Tank.priorityPullerHeal,Melee.tick
    Survival.critical=function() return false end;Survival.support=function() return false end
    Catalog.refresh=function() return false end;Tank.priorityPullerHeal=function() return false end
    local called,resumed=0,0;Melee.tick=function(_,onlySwings)
        if onlySwings then resumed=resumed+1 else called=called+1 end
    end
    local routines={}
    for _,name in ipairs({'tankchangecheck','configheal','extraheal','aggrocheck','healxt','healgroup','rezcheck','medtime','buffcheck','buffgroup'}) do
        routines[name]=r.funcs[name];r.funcs[name]=function() end
    end
    Tank.priorityHeal=function() return true end
    r:call('classmainloop');eq(called,0,'priority heal preempts optional melee')
    local previousAfter=Melee.afterHeal;local handedOff=0
    Melee.afterHeal=function() handedOff=handedOff+1 end
    Tank.priorityHeal=function() r.counts.castRequests=r.counts.castRequests+1;return true end
    r:call('classmainloop');eq(handedOff,1,'completed priority heal gets an immediate handoff before early return')
    Melee.afterHeal=previousAfter
    Tank.priorityHeal=function() return false end
    r.funcs.healgroup=function() r.counts.castRequests=r.counts.castRequests+1 end
    r:call('classmainloop');eq(called,0,'group heal cast preempts optional DPS casts for the entire pass')
    eq(resumed,1,'finished healing pass may request stationary swing resumption only')
    r.funcs.healgroup=function() end
    r:call('classmainloop');eq(called,1,'quiet healing pass permits optional melee')
    -- The real main loop must allow buffs with only a friendly manual
    -- XTarget, for both values of the Auto Melee setting.
    r:set({},'groupbufftimer',0);r:set({},'buffrecasttimer',0)
    r:set({},'tankname','Zeakus')
    mock.values['Group.Member[Zeakus].Type']='PC';mock.values['Group.Member[Zeakus].PctHPs']='100'
    local groupBuffs,tankBuffs=0,0
    r.funcs.buffgroup=function() groupBuffs=groupBuffs+1 end
    r.funcs.buffcheck=function() tankBuffs=tankBuffs+1 end
    mock.values['Me.XTarget[4].ID']='123';mock.values['Me.XTarget[4].TargetType']='Group Tank'
    for _,mode in ipairs({0,1}) do
        r:set({},'UseMelee',mode);r:call('classmainloop')
    end
    eq(groupBuffs,2,'friendly PC pin permits group buffs with melee off and on')
    eq(tankBuffs,2,'friendly PC pin permits tank buffs with melee off and on')
    mock.values['Me.XTarget[4].ID']='500';mock.values['Me.XTarget[4].TargetType']='Auto Hater'
    mock.values['Spawn[id 500].Distance']='200'
    r:call('classmainloop')
    eq(groupBuffs,2,'hostile sparse slot blocks group buffs even beyond melee range')
    eq(tankBuffs,2,'hostile sparse slot blocks tank buffs')

    for name,f in pairs(routines) do r.funcs[name]=f end
    Survival.critical,Survival.support,Catalog.refresh,Tank.priorityHeal,Tank.priorityPullerHeal,Melee.tick=
        critical,support,refresh,priority,puller,tick

    Tank.protectionSafe,Coord.remote,Buffs.selfStacks=protection,remote,stacks
    mock.values=saved
    print('PASS cleric opt-in melee, rear positioning, health/aggro/camp guards, target confirmation, heal retarget, Yaulp movement confirmation, friendly XTarget downtime and DPS interruption')
end
