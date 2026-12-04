return function(setup, mock, eq)
    local Safety = require('automacros.bard_safety')
    local Observer = require('automacros.observer')
    local savedValues = mock.values
    local originalEnsure, originalRead = Observer.ensure, Observer.read
    local snapshot
    Observer.ensure = function() end
    Observer.read = function() return snapshot end
    mock.values = {
        ['Zone.ID']='116', ['Me.ID']='10', ['Me.PctHPs']='100',
        ['Me.Combat']='TRUE', ['Stick.Active']='TRUE', ['Me.Casting.ID']='123',
        ['Group.Members']='2', ['Group.MainTank.ID']='20',
        ['Group.Member[1].ID']='20', ['Group.Member[1].Class.ShortName']='WAR',
        ['Group.Member[1].PctHPs']='100', ['Group.Member[1].OtherZone']='FALSE',
        ['Group.Member[1].Offline']='FALSE',
        ['Group.Member[2].ID']='30', ['Group.Member[2].Name']='Dantea',
        ['Group.Member[2].Class.ShortName']='MNK',
        ['Group.Member[2].OtherZone']='FALSE', ['Group.Member[2].Offline']='FALSE',
        ['Spawn[id 100].Type']='NPC', ['Spawn[id 100].Y']='100',
        ['Spawn[id 100].X']='0', ['Spawn[id 100].Z']='0',
        ['Spawn[id 100].TargetOfTarget.ID']='30',
    }
    local settings = {ReturnToCamp=1,AutoCampZone=116,AutoCampY=0,AutoCampX=0,AutoCampZ=0,AutoCampRadius=60,castready=10}
    local runtime = {
        get=function(_,_,key) return settings[key] end,
        set=function(_,_,key,value) settings[key]=value end,
        command=function(_,_,line) mock.commands[#mock.commands+1]=line end,
        log=function() end,
    }
    local function issued(start, line)
        for i=start+1,#mock.commands do if mock.commands[i]==line then return true end end
        return false
    end
    local focus={id=100}
    local list={focus}
    local before=#mock.commands
    settings.ReturnToCamp=0
    runtime.campAnchorSet=nil
    eq(Safety.hold(runtime,focus,list),false,'startup coordinates without a camp do not block songs')
    settings.ReturnToCamp=1
    eq(Safety.hold(runtime,focus,list),true,'hold songs on incoming monk pull')
    assert(issued(before,'/stopcast'),'cancel repeating song at handoff')
    assert(issued(before,'/squelch /attack off'),'hold melee during handoff')
    eq(settings.castready,0,'release cancelled song timer')
    mock.values['Spawn[id 100].Y']='10'
    eq(Safety.hold(runtime,focus,list),false,'arrival releases hold without tank pickup confirmation')
    mock.values['Spawn[id 100].TargetOfTarget.ID']='20'
    eq(Safety.hold(runtime,focus,list),false,'resume only after in-camp tank pickup')
    mock.values['Spawn[id 100].Y']='100'
    eq(Safety.hold(runtime,focus,list),true,'tank victim outside camp still holds songs')
    snapshot={'autolua-assist','30','100','FALSE','1','0'}
    eq(Safety.hold(runtime,nil,{}),true,'remote monk hate holds songs before bard sees mob')
    snapshot={'autolua-assist','30','0','FALSE','0','0'}
    eq(Safety.hold(runtime,nil,{}),false,'resume downtime after pull clears')
    mock.values['Spawn[id 100].Y']='10'
    mock.values['Spawn[id 100].TargetOfTarget.ID']='20'
    mock.values['Spawn[id 30].Y']='100';mock.values['Spawn[id 30].X']='0';mock.values['Spawn[id 30].Z']='0'
    snapshot={'autolua-assist','30','100','FALSE','1','0'}
    eq(Safety.hold(runtime,focus,list),false,'returning monk position does not block mob already in camp')
    mock.values['Spawn[id 200].Y']='100';mock.values['Spawn[id 200].X']='0';mock.values['Spawn[id 200].Z']='0'
    snapshot={'autolua-assist','30','200','FALSE','1','0'}
    eq(Safety.hold(runtime,focus,list),true,'separate incoming mob still holds songs during existing fight')
    snapshot={'autolua-assist','30','100','FALSE','1','0'}
    mock.values['Me.XTarget']='1';mock.values['Me.XTargetSlots']='10'
    mock.values['Me.XTarget[5].ID']='100'
    mock.values['Spawn[id 100].TargetOfTarget.ID']='0'
    mock.values['Spawn[id 100].PctHPs']='98'
    before=#mock.commands
    eq(Safety.hold(runtime,focus,list),false,'single damaged mob in camp releases hold despite missing victim and remote snapshot')
    assert(not issued(before,'/squelch /attack off'),'established single fight does not disable melee')
    mock.values['Spawn[id 100].PctHPs']='99'
    eq(Safety.hold(runtime,focus,list),false,'in-camp arrival does not require damaged HP')
    mock.values['Spawn[id 100].PctHPs']='98';mock.values['Spawn[id 100].Y']='100'
    eq(Safety.hold(runtime,focus,list),true,'damaged mob outside camp remains held')
    mock.values['Spawn[id 100].Y']='10';mock.values['Me.XTarget']='2'
    mock.values['Spawn[id 200].Y']='20'
    eq(Safety.hold(runtime,focus,{focus,{id=200}}),false,'multiple in-camp mobs resume without tank victim data')
    mock.values['Me.XTarget']='0';mock.values['Me.XTarget[5].ID']='0'
    mock.values['Spawn[id 100].TargetOfTarget.ID']='20'
    mock.values['Spawn[id 30].Y']='10'
    eq(Safety.hold(runtime,focus,list),false,'in-camp monk fighting does not deadlock songs')
    snapshot={'autolua-assist','30','0','FALSE','0','0'}
    mock.values['Spawn[id 100].Y']='100'
    runtime.bardCC={kind='mez',id=101,issued=true}
    before=#mock.commands
    eq(Safety.hold(runtime,focus,list),true,'unsecured pull still held during emergency mez')
    assert(not issued(before,'/stopcast'),'do not interrupt emergency add mez each pulse')
    settings.ReturnToCamp=0
    eq(Safety.hold(runtime,focus,list),true,'paused camp movement preserves handoff safety')
    settings.AutoCampZone=999
    eq(Safety.hold(runtime,focus,list),false,'different-zone anchor does not gate current fight')
    eq(runtime.bardPullHeld,false,'invalid camp removes stale slow restriction')
    settings.AutoCampZone=116
    local Bard = require('automacros.bard')
    local Class = require('automacros.brd')
    local updateFocus, defense, control = Bard.updateFocus, Bard.defense, Bard.control
    local controlChecked = false
    Bard.updateFocus = function() return focus,list end
    Bard.defense = function() return false end
    Bard.control = function(r) controlChecked = r.bardPullHeld; return false end
    runtime.call = function() error('normal songs must not run during handoff') end
    settings.ReturnToCamp=1
    Class.classmainloop(runtime)
    eq(controlChecked,true,'class loop gates normal songs while retaining emergency control')
    -- Replay arrival through the class loop, rather than only testing hold().
    -- Normal control (including slows) runs, then actual melee can engage.
    mock.values['Spawn[id 100].Y']='10'
    mock.values['Spawn[id 100].TargetOfTarget.ID']='0'
    mock.values['Target.ID']='100';mock.values['Me.Combat']='FALSE'
    mock.values['Me.XTarget']='1';mock.values['Me.XTarget[1].ID']='100'
    focus.hp=98;focus.dist=10;focus.los=true
    settings.UseMelee=1;settings.AutoAssistAt=98
    before=#mock.commands
    Class.classmainloop(runtime)
    eq(controlChecked,false,'arrival restores normal slow scheduling')
    assert(issued(before,'/squelch /attack on'),'arrival resumes actual melee without victim confirmation')
    mock.values['Me.Combat']='TRUE'
    Bard.updateFocus, Bard.defense, Bard.control = updateFocus, defense, control

    mock.values['Me.XTarget']='1';mock.values['Me.XTarget[1].ID']='100'
    mock.values['Me.AltAbilityReady[Fading Memories]']='TRUE'
    mock.values['Me.AltAbility[Fading Memories].Spell.Mana']='100'
    mock.values['Me.CurrentMana']='1000'
    before=#mock.commands
    eq(Safety.escape(runtime),false,'hate-list membership alone does not fade')
    mock.values['Spawn[id 100].TargetOfTarget.ID']='10'
    mock.values['Me.CurrentMana']='50'
    eq(Safety.escape(runtime),false,'insufficient mana preserves defensive fallback')
    mock.values['Me.CurrentMana']='1000'
    mock.values['Me.AltAbilityReady[Fading Memories]']='FALSE'
    eq(Safety.escape(runtime),false,'unready fade preserves defensive fallback')
    mock.values['Me.AltAbilityReady[Fading Memories]']='TRUE'
    eq(Safety.escape(runtime),true,'confirmed NPC victim triggers fade at full health')
    assert(issued(before,'/alt act 212'),'request Fading Memories')
    eq(runtime.bardCC,nil,'clear control target when escaping')
    before=#mock.commands
    eq(Safety.escape(runtime),true,'pending fade blocks immediate recasting')
    assert(not issued(before,'/alt act 212'),'do not repeat pending fade')
    mock.values['Me.Invis']='TRUE'
    eq(Safety.escape(runtime),true,'confirm escape invisibility')
    eq(runtime.bardFadePending,nil,'confirmed fade clears pending request')
    eq(Safety.escape(runtime),true,'preserve invisibility after fade')
    mock.values['Spawn[id 100].Y']='100'
    before=#mock.commands
    eq(Safety.escape(runtime,focus,list),true,'stay hidden while pull is unsecured')
    assert(not issued(before,'/makemevisible'),'do not expose bard before mob reaches camp')
    mock.values['Spawn[id 100].TargetOfTarget.ID']='20'
    mock.values['Spawn[id 100].Y']='10'
    eq(Safety.escape(runtime,focus,list),true,'safe pickup starts visibility recovery')
    assert(issued(before,'/makemevisible'),'resume after owned fade when tank has mob')
    mock.values['Me.Invis']='FALSE'
    mock.values['Spawn[id 100].TargetOfTarget.ID']='10'
    before=#mock.commands
    eq(Safety.escape(runtime),false,'backoff prevents repeated fade request')
    assert(not issued(before,'/alt act 212'),'no fade spam on stale victim data')
    mock.time=mock.time+10001
    eq(Safety.escape(runtime),true,'retry available after backoff')
    mock.time=mock.time+2001
    mock.values['Spawn[id 100].TargetOfTarget.ID']='20'
    eq(Safety.escape(runtime),false,'unconfirmed fade releases to handoff checks')
    runtime.bardFadeOwned=nil
    mock.values['Me.Invis']='TRUE'
    before=#mock.commands
    eq(Safety.escape(runtime,focus,list),true,'manual invisibility holds casting')
    assert(not issued(before,'/makemevisible'),'manual invisibility is preserved')
    Observer.ensure, Observer.read = originalEnsure, originalRead
    mock.values = savedValues
    print('PASS bard in-camp tank handoff, remote pulls, emergency mez and confirmed fade recovery')
end
