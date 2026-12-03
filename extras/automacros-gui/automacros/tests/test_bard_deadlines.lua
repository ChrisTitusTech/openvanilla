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
    r.funcs.songitem=function(_,item) selected=item;return true end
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
    r.songAttempts={};selected=nil
    mock.values['Me.BuffDuration[Aria].Raw']='9000'
    mock.values['Me.BuffDuration[March].Raw']='10000'
    mock.values['Me.BuffDuration[Pulse].Raw']='11000'
    mock.values['Me.BuffDuration[Arcane].Raw']='15000'
    eq(Bard.scheduleCombat(r),true,'clustered core refresh starts even without a due secondary')
    eq(selected,'Aria','reserve the full refresh sequence instead of idling until individual expiry')
    mock.values['Me.BuffDuration[Pulse].Raw']='15000'
    mock.values['Me.BuffDuration[Arcane].Raw']='0'
    r.songAttempts={};selected=nil
    mock.values['Me.BuffDuration[Aria].Raw']='8000'
    mock.values['Me.BuffDuration[March].Raw']='9000'
    eq(Bard.scheduleCombat(r),true,'clustered core expirations reserve both refresh casts')
    eq(selected,'Aria','refresh core early instead of letting secondary delay the second core')
    r.songAttempts={};selected=nil
    mock.values['Me.BuffDuration[Arcane].Raw']='15000'
    eq(Bard.scheduleCombat(r),true,'proactive core refresh replaces item before clustered deadlines')
    eq(selected,'Aria','clustered deadlines suppress item and refresh core first')
    for _,spell in pairs(songs) do mock.values['Me.BuffDuration['..spell..'].Raw']='15000' end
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
    -- Use the real single-attempt click path; native readiness can stay true
    -- until the cast completes and must never cause a second useitem.
    mock.values['FindItem[Test Click].CastTime.Raw']='6000'
    local before,started=#mock.commands,mock.time
    eq(Bard.songItem(r,'Test Click'),true,'optional click issued once')
    eq(mock.time,started,'single-attempt click does not wait on item readiness')
    eq(r:get({},'castready'),65,'actual six-second item cast reserves its song slot')
    eq(#mock.commands,before+1,'one useitem command without a retry')
    eq(Bard.songItem(r,'Test Click'),false,'pending click cannot be duplicated')
    mock.values['Me.Casting.ID']='123';mock.time=mock.time+3000
    Bard.updateSongItem(r)
    assert(r.bardSongItem,'ready flag while casting is not completion')
    mock.values['Me.Casting.ID']='0';mock.values['Me.ItemReady[Test Click]']='FALSE'
    Bard.updateSongItem(r)
    eq(r.bardSongItem,nil,'cooldown after cast confirms item activation')
    mock.values['Me.ItemReady[Test Click]']='TRUE'
    eq(Bard.songItem(r,'Test Click'),true,'new request can be observed independently')
    mock.time=r.bardSongItem.deadline
    before=#mock.commands;Bard.updateSongItem(r)
    eq(r.bardSongItem,nil,'failed click observation has a bounded timeout')
    eq(#mock.commands,before,'unconfirmed click is logged without another useitem')
    assert(r.messages[#r.messages]:find('unconfirmed',1,true),'failed click diagnosis')
    mock.values['Me.Standing']='FALSE'
    eq(Bard.songItem(r,'Test Click'),false,'optional click cannot spend time standing before a core deadline')
    -- Refresh before the old six-second lead: an ordinary song plus mez
    -- and retargeting can otherwise leave less than one mez cast to expiry.
    mock.values['Me.Standing']='TRUE';mock.values['Me.Casting.ID']='0'
    mock.values['Target.ID']='124';mock.values['Target.Mezzed.SpellID']='1234'
    mock.values['Target.Mezzed.Duration.Raw']='17000'
    mock.values['Me.Gem[Guard Mez]']='7';mock.values['Me.GemTimer[Guard Mez].Raw']='0'
    mock.values['Spell[Guard Mez].MyCastTime.Raw']='2850';mock.values['Spell[Guard Mez].Range']='200'
    r:set({},'mezsong','Guard Mez');r:set({},'UseMez',1);r:set({},'castready',0)
    r.bardControl={[124]={}};r.bardCC={id=124,kind='mez',spell='Guard Mez',issued=true,verifyAt=mock.time}
    local focus={id=123,hp=50,dist=20,los=true,level=110}
    local add={id=124,hp=100,dist=20,los=true,level=110}
    Bard.control(r,focus,{focus,add})
    eq(r.bardControl[124].mezLead,8000,'mez lead covers ordinary cast, refresh cast and retarget margin')
    local expires=r.bardControl[124].mezExpires
    mock.time=mock.time+10000;mock.values['Target.Mezzed.Duration.Raw']='7000'
    selected=nil
    eq(Bard.control(r,focus,{focus,add}),true,'refresh add while seven seconds remain')
    eq(selected,'Guard Mez','mez refresh gets ahead of the next ordinary song')
    assert(r.bardCC.issued,'refresh was issued rather than deferred by old six-second guard')
    assert(expires-mock.time>2850+3350,'refresh leaves time for an ordinary song plus mez')
    mock.values=saved;mock.time=time
    print('PASS bard recovering-core deadlines, retry guards, optional item and downtime safety')
end
