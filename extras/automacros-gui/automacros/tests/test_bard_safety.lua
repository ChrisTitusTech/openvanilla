return function(setup, mock, eq)
    local Safety = require('automacros.bard_safety')
    local savedValues = mock.values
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
    eq(Safety.escape(runtime,focus,list),true,'stay hidden while bard is still attacked')
    assert(not issued(before,'/makemevisible'),'do not expose bard while still attacked')
    mock.values['Spawn[id 100].TargetOfTarget.ID']='20'
    eq(Safety.escape(runtime,focus,list),true,'safe pickup outside camp starts visibility recovery')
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
    eq(Safety.escape(runtime),false,'unconfirmed fade releases to normal loop')
    runtime.bardFadeOwned=nil
    mock.values['Me.Invis']='TRUE'
    before=#mock.commands
    eq(Safety.escape(runtime,focus,list),true,'manual invisibility holds casting')
    assert(not issued(before,'/makemevisible'),'manual invisibility is preserved')
    mock.values = savedValues
    print('PASS bard confirmed fade recovery independent of camp')
end
