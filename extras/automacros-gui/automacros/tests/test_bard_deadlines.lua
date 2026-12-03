return function(setup,mock,eq)
    local Bard=require('automacros.bard')
    local r=setup('brd')
    local saved,time=mock.values,mock.time
    mock.values={['Me.Standing']='TRUE',['Me.PctHPs']='100',['Me.PctEndurance']='100',
        ['Me.PctMana']='100',['Me.CurrentMana']='10000',
        ['FindItem[Test Click].ID']='1',['Me.ItemReady[Test Click]']='TRUE'}
    local selected
    r.funcs.songqueue=function(_,spell) selected=spell end
    r.funcs.itemnow=function(_,item) selected=item end
    r:set({},'UseSlow',0);r:set({},'darksword','Test Click')
    r:set({},'bmsong','NULL');r:set({},'regensong','NULL')
    local songs={song3='Aria',song2='March',song5='Pulse',song1='Arcane',song4='Suffering'}
    for key,spell in pairs(songs) do
        r:set({},key,spell)
        mock.values['Me.Gem['..spell..']']='1'
        mock.values['Me.GemTimer['..spell..'].Raw']='0'
        mock.values['Me.BuffDuration['..spell..'].Raw']='15000'
        mock.values['Spell['..spell..'].MyCastTime.Raw']='2850'
    end
    mock.values['Me.BuffDuration[Aria].Raw']='500'
    mock.values['Me.GemTimer[Aria].Raw']='2000'
    mock.values['Me.BuffDuration[Arcane].Raw']='0'
    eq(Bard.scheduleCombat(r),false,'recovering core gem still blocks secondary spending its deadline')
    eq(selected,nil,'no optional cast while imminent core is temporarily unavailable')
    mock.values['Me.BuffDuration[Arcane].Raw']='15000'
    eq(Bard.scheduleCombat(r),false,'recovering core gem also blocks item click')
    mock.values['Me.GemTimer[Aria].Raw']='0'
    r.songAttempts={Aria=mock.time+1000}
    eq(Bard.scheduleCombat(r),false,'recent core attempt retains its deadline during observation guard')
    -- Another core must not hide a still more urgent unavailable core.
    mock.values['Me.BuffDuration[March].Raw']='5000'
    eq(Bard.scheduleCombat(r),false,'wait for most urgent core instead of delaying it with another song')
    mock.time=mock.time+1000
    eq(Bard.scheduleCombat(r),true,'critical core retried once its observation guard ends')
    eq(selected,'Aria','recover earliest core first')
    for _,spell in pairs(songs) do mock.values['Me.BuffDuration['..spell..'].Raw']='15000' end
    mock.values['Me.BuffDuration[Arcane].Raw']='0';r.songAttempts={};selected=nil
    eq(Bard.scheduleCombat(r),true,'secondary rotation resumes once core has time')
    eq(selected,'Arcane','secondary stays useful after core recovery')
    -- Recovery songs obey the same deadline rule during downtime.
    r:set({},'regensong','Crescendo')
    mock.values['Me.Gem[Crescendo]']='11';mock.values['Me.GemTimer[Crescendo].Raw']='0'
    mock.values['Spell[Crescendo].MyCastTime.Raw']='3000'
    mock.values['Group.Members']='1';mock.values['Group.Member[1].ID']='123'
    mock.values['Group.Member[1].PctHPs']='70'
    mock.values['Me.BuffDuration[Aria].Raw']='500';mock.values['Me.GemTimer[Aria].Raw']='2000'
    selected=nil
    eq(Bard.scheduleCombat(r,true),false,'downtime regen cannot spend a recovering core deadline')
    eq(selected,nil,'no downtime song delays the urgent core')
    mock.values=saved;mock.time=time
    print('PASS bard recovering-core deadlines, retry guards, optional item and downtime safety')
end
