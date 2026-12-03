-- Replay Divine retry and cast-completion failures without a game process.
return function(setup,mock,eq)
    local Cast=require('automacros.cast')
    local Tank=require('automacros.tank')
    local mq=require('mq')
    local r=setup('clr')
    local saved,time,oldAA=mock.values,mock.time,Cast.aa
    mock.values={['Me.ID']='101',['Me.PctHPs']='100',['Me.Standing']='TRUE',
        ['Me.CurrentMana']='10000',['Me.Casting.ID']='0',
        ['Me.XTarget']='1',['Me.XTarget[1].ID']='99',['Me.XTarget[1].Named']='TRUE',
        ['Spawn[id 123].ID']='123',['Spawn[id 123].PctHPs']='100',
        ['Spawn[id 123].Distance']='10',['Target.ID']='123',['Target.BuffsPopulated']='TRUE',
        ['Me.AltAbilityReady[463]']='TRUE',['Me.AltAbility[463].Spell.Name']='Guardian',
        ['Spell[Guardian].StacksTarget']='TRUE',
        ['Me.Gem[Remedy]']='1',['Me.SpellReady[Remedy]']='TRUE',['Me.GemTimer[Remedy].Raw']='0',
        ['FindItem[=Emerald].StackCount']='100',
        ['Me.Gem[Divine]']='12',['Me.SpellReady[Divine]']='TRUE',
        ['Spell[Divine].StacksTarget']='TRUE',
        ['Macro.Return.Equal[CAST_SUCCESS]']='FALSE',
        ['Macro.Return.Equal[CAST_TAKEHOLD]']='FALSE'}
    r:set({},'tankid',123);r:set({},'tankname','Tank')
    r:set({},'remedyheal1','Remedy');r:set({},'healpoint',80)
    local heals,attempts=0,0
    r.funcs.spellqueue=function() heals=heals+1;return 'CAST_SUCCESS' end
    Cast.aa=function() attempts=attempts+1;return 'CAST_INTERRUPTED' end
    eq(Tank.priorityHeal(r,{}),true,'start protective AA while healthy')
    eq(attempts,1,'one Guardian attempt')
    for i=1,6 do mock.time=mock.time+3000;Tank.priorityHeal(r,{}) end
    eq(attempts,1,'interrupted Guardian cannot restart every three seconds')
    mock.values['Spawn[id 123].PctHPs']='77';r.tankAANext={}
    r.tankAANext['Divine Guardian']=mq.gettime()+12000
    Tank.priorityHeal(r,{})
    eq(attempts,1,'moderately hurt tank gets healing before Guardian')
    eq(heals,1,'ready direct heal used')
    mock.values['Spawn[id 123].PctHPs']='100'
    mock.values['Target.Buff[=Guardian].ID']='222'
    Tank.priorityHeal(r,{})
    eq(attempts,1,'existing Guardian prevents refresh even if AA reports ready')
    mock.values['Target.Buff[=Guardian].ID']=nil
    mock.values['Target.BuffsPopulated']='FALSE';Tank.priorityHeal(r,{})
    eq(attempts,1,'unknown target buffs defer preventive AA')
    mock.values['Target.BuffsPopulated']='TRUE'
    mock.values['Group.Members']='1';mock.values['Group.Member[1].ID']='124'
    mock.values['Group.Member[1].PctHPs']='60';Tank.priorityHeal(r,{})
    eq(attempts,1,'injured group member also defers protection')
    mock.values['Group.Member[1].PctHPs']='100'
    Cast.aa=function()
        attempts=attempts+1;mock.values['Me.AltAbilityReady[463]']='FALSE';return 'CAST_SUCCESS'
    end
    Tank.priorityHeal(r,{})
    eq(attempts,1,'ready flag cannot bypass the remaining failed-attempt delay')
    mock.time=mock.time+12000
    Tank.priorityHeal(r,{})
    eq(attempts,2,'ready protection can succeed after failed-attempt backoff')
    eq(r.activeCast,nil,'completed AA releases cast tracking')
    Cast.aa=oldAA

    -- Completion tracking uses the real Cast.aa, not the policy stub above.
    local command,waitCast=r.command,r.waitCast
    local waited=false
    r.command=function(self,s,line)
        mock.commands[#mock.commands+1]=line
        if line=='/squelch /alt act 463' then mock.values['Me.Casting.ID']='222' end
    end
    r.waitCast=function()
        waited=true
        -- The game can report the AA ready while its cast is still active.
        eq(mock.values['Me.AltAbilityReady[463]'],'TRUE','AA readiness alone is not completion')
        mock.values['Me.Casting.ID']='0';mock.values['Me.AltAbilityReady[463]']='FALSE'
    end
    mock.values['Me.AltAbilityReady[463]']='TRUE'
    eq(Cast.aa(r,463),'CAST_SUCCESS','protective AA waits for actual cast completion')
    eq(waited,true,'completion wait executed')
    mock.values['Me.AltAbilityReady[463]']='TRUE'
    r.waitCast=function()
        mock.values['Me.Casting.ID']='0'
        mock.events.autolua_cast_2.cb()
    end
    eq(Cast.aa(r,463),'CAST_INTERRUPTED','native interruption retained for AA')
    r.waitCast=function() mock.values['Me.Casting.ID']='0';return 'CAST_INTERRUPTED' end
    eq(Cast.aa(r,463),'CAST_INTERRUPTED','monitor cancellation is not mistaken for success')
    r.command=command;r.waitCast=waitCast
    mock.values['Me.AltAbilityReady[463]']='TRUE'
    eq(Cast.aa(r,463),'CAST_NOTREADY','rejected activation without a started cast has a bounded failure')

    -- Protective casts yield to a ready heal at moderate HP, while healing
    -- casts keep the existing near-death preemption rules.
    mock.values['Spawn[id 123].PctHPs']='77'
    mock.values['Me.CastTimeLeft']='2000'
    r.activeCast={spell='Guardian',targetId=123,protection=true};r.tankWaitNext=0
    eq(Tank.monitorWait(r,true),true,'Guardian yields to a ready heal at 77 percent')
    mock.values['Me.CastTimeLeft']='4294967230';r.tankWaitNext=0
    eq(Cast.remaining(),0,'wrapped negative cast countdown is already finished')
    eq(Tank.monitorWait(r,true),false,'timer underflow cannot interrupt a completed protective cast')
    mock.values['Me.CastTimeLeft']='2000'
    r.activeCast={spell='Remedy',targetId=123};r.tankWaitNext=0
    eq(Tank.monitorWait(r,true),false,'ordinary tank heal is not cancelled at moderate HP')
    r.activeCast=nil

    r:set({},'DivineBuff','Divine');r:set({},'DivineBuffOn',1);r:set({},'DivineBuffRecast',1)
    mock.values['Spawn[id 123].PctHPs']='100'
    local calls,result=0,'CAST_NOTREADY'
    r.funcs.buffqueue=function() calls=calls+1;return result end
    mock.values['Me.SpellReady[Divine]']='FALSE'
    eq(r:call('divineusage'),'CAST_SKIPPED','unready Divine is skipped before queueing')
    eq(calls,0,'no not-ready spam')
    mock.values['Me.SpellReady[Divine]']='TRUE'
    eq(r:call('divineusage'),'CAST_NOTREADY','use actual Lua failure result')
    mock.time=mock.time+3000;r:call('divineusage')
    eq(calls,1,'failure backoff survives repeated passes')
    eq(r:get({},'DivineBuffRecast'),1,'failure retains pending buff request')
    mock.time=mock.time+7000;result='CAST_SUCCESS'
    mock.values['Me.GemTimer[Divine].Raw']='90000'
    eq(r:call('divineusage'),'CAST_SUCCESS','success uses Lua return despite false Macro.Return')
    eq(r:get({},'DivineBuffRecast'),0,'success clears pending request')
    r:set({},'DivineBuffRecast',1);mock.time=mock.time+10000;r:call('divineusage')
    eq(calls,2,'stale buff cache cannot reset successful spell cooldown')
    -- A different recipient can receive the spell when actually ready.
    r:set({},'tankid',124);mock.values['Spawn[id 124].PctHPs']='100'
    result='CAST_TAKEHOLD'
    eq(r:call('divineusage'),'CAST_TAKEHOLD','recipient backoff does not carry to new tank')
    eq(r:get({},'DivineBuffRecast'),0,'take-hold clears stale request')
    mock.values['Spawn[id 124].PctHPs']='46';mock.time=mock.time+100000
    r:call('divineusage');eq(calls,3,'Divine cannot cast on tank needing healing')
    r:set({},'tankid',123);mock.values['Spawn[id 123].PctHPs']='46'
    local before=heals
    eq(require('automacros.shared').buffqueue(r,'Divine',123),'CAST_SKIPPED','buffqueue rechecks healing need after target acquisition')
    eq(heals,before,'unsafe protection never reaches spellqueue')
    -- The legacy fallback previously bypassed the preventive-AA policy.
    mock.values['Spawn[id 123].PctHPs']='77';mock.values['Spawn[id 123].Type']='PC'
    mock.values['Me.XTarget']='3';mock.values['Me.AltAbilityReady[463]']='TRUE'
    mock.values['Me.AltAbilityReady[1065]']='TRUE'
    r.tankAANext={['Divine Guardian']=mq.gettime()+30000}
    local fallbackAAs,fallbackHeal=0,nil
    r.funcs.aanow=function() fallbackAAs=fallbackAAs+1 end
    r.funcs.autocastmemorized=function(_,spell) fallbackHeal=spell;return 'CAST_SUCCESS' end
    r:call('healqueue',123)
    eq(fallbackAAs,0,'legacy healqueue cannot bypass Guardian/regen retry policy')
    eq(fallbackHeal,'Remedy','legacy fallback still delivers the needed direct heal')
    mock.values=saved;mock.time=time
    print('PASS Divine completion, target effects, failure backoff, Lua results and healing priority')
end
