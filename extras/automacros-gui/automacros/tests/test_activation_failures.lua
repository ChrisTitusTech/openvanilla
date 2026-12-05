return function(setup,mock,eq)
    local saved,savedClass=mock.values,mock.class
    mock.values={}
    local monk=setup('mnk')
    monk:set({},'MonkUseAbilities',0);monk:set({},'AutoPull',0)
    local M=require('automacros.mnk')
    mock.values={['Me.PctHPs']='100',['Me.CurrentHPs']='10000',['Me.MaxHPs']='10000',
        ['Me.Standing']='TRUE',['Me.Casting.ID']='0',['Me.CurrentEndurance']='10000'}
    local s=monk.monk
    local a={kind='disc',name='Test Burn',cast=0,ready=function() return true end}
    local at=mock.time
    s.abilityPending={ability=a,requested=at,slot=true,deadline=at+2500}
    M.event_abilityreject(monk,'You cannot use this discipline while recovering.')
    eq(s.abilityPending.rejection,'You cannot use this discipline while recovering.','client rejection attributed to pending disc')
    mock.time=at+1100;M.classmainloop(monk)
    assert(s.abilityPending,'delayed activation not prematurely abandoned at one second')
    mock.time=at+2600;M.classmainloop(monk)
    eq(s.abilityPending,nil,'unconfirmed burn clears after bounded confirmation window')
    assert(s.abilityRetry[a.name]>=mock.time+12000,'failed burn receives longer cooldown backoff')
    assert(table.concat(monk.messages,'\n'):find('rejection=You cannot',1,true),'rejection is included in failure diagnostic')
    s.abilityPending={ability=a,requested=mock.time,slot=true,deadline=mock.time+2500}
    mock.values['Me.ActiveDisc.Name']='Test Burn';M.classmainloop(monk)
    eq(s.lastAbility,'Test Burn','active discipline confirms delayed activation')

    mock.values['Me.ActiveDisc.Name']='NULL'
    mock.values['Spell[Test Burn].RecastTime.Raw']='3000'
    mock.values['Spell[Test Burn].Duration.TotalSeconds']='10'
    s.abilityPending={ability=a,requested=mock.time,slot=true,deadline=mock.time+2500}
    M.event_abilityactivated(monk,'You activate Other Discipline.','Other Discipline')
    eq(s.abilityPending.activationObserved,nil,'unrelated activation cannot confirm pending burn')
    M.event_abilityactivated(monk,'You activate Test Burn.','Test Burn')
    M.classmainloop(monk)
    eq(s.abilityPending,nil,'client activation confirms burn with missing native active-disc data')
    assert(s.observedDisc and s.observedDisc.expires>mock.time,'client-confirmed active disc protects its slot')
    assert(table.concat(monk.messages,'\n'):find('evidence=client-activation',1,true),'confirmation source is explicit')
    M.event_discended(monk);eq(s.observedDisc,nil,'explicit discipline end releases observed slot')

    mock.values={}
    local bard=setup('brd')
    local B=require('automacros.bard')
    mock.values={['Me.Standing']='TRUE',['Me.Casting.ID']='0',['Target.ID']='500',
        ['Target.BuffsPopulated']='TRUE',['Target.Slowed.SpellID']='0'}
    local mob={id=500,hp=100,dist=20,los=true,level=100}
    local function pending()
        bard.bardArea=nil
        bard.bardControl={[500]={}}
        bard.bardLastCC={slow={id=500,expires=mock.time+5000}}
        bard.bardCC={id=500,kind='slow',spell='Test Slow',issued=true,verifyAt=mock.time+5000}
        bard:set({},'castready',50)
    end
    pending()
    B.resisted(bard,'Your target resisted the Other Spell spell.','Other Spell')
    eq(bard.bardCC.resisted,nil,'unrelated resist does not alter slow attempt')
    B.resisted(bard,'Your target resisted the Test Slow spell.','Test Slow')
    eq(bard.bardCC.resisted,true,'explicit matching resist captured')
    B.control(bard,mob,{mob})
    eq(bard.bardCC,nil,'explicit resist releases cast/verify wait promptly')
    eq(bard:get({},'castready'),0,'failed slow does not hold stale song timer')
    eq(bard.bardControl[500].slowImmune,nil,'resist is retryable, not permanent immunity')
    eq(bard.bardControl[500].nextTry,mock.time+1000,'first resisted slow gets bounded faster retry')
    pending();B.slowFailure(bard);B.control(bard,mob,{mob})
    eq(bard.bardControl[500].slowImmune,true,'explicit immunity remains permanent for this tracked NPC')
    eq(bard.bardCC,nil,'immunity stops verification promptly')
    local named={{id=500,named=true},{id=501,named=true}}
    bard.bardControl={[500]={immune=true},[501]={immune=true}}
    eq(B.updateEmergency(bard,named),true,'two explicitly mez-immune named mobs trigger emergency')
    assert(bard.bardEmergency:find('mez-immune',1,true),'emergency warning is visible')
    eq(B.songItem(bard,'Optional Clicky'),false,'emergency suppresses optional clickies')
    eq(B.selo(bard),false,'emergency suppresses speed upkeep')
    bard:set({},'castready',0);bard:set({},'song3','Emergency Aria')
    mock.values['Me.Gem[Emergency Aria]']='3';mock.values['Me.CurrentMana']='10000'
    mock.values['Spell[Emergency Aria].Mana']='1';mock.values['Spell[Emergency Aria].MyCastTime.Raw']='1000'
    local queued;local song=bard.funcs.songqueue
    bard.funcs.songqueue=function(_,name) queued=name end
    B.scheduleCombat(bard,false)
    eq(queued,'Emergency Aria','essential group song remains active in emergency')
    bard.funcs.songqueue=song
    eq(B.updateEmergency(bard,{{id=500,named=true}}),false,'emergency clears when the extra named is gone')
    mock.values,mock.class=saved,savedClass
    print('PASS monk delayed burn confirmation/rejection backoff and bard scoped resist/immune handling')
end
