-- Exercise the native group travel receivers without starting game clients.
return function(setup,mock,eq)
    local Travel=require('automacros.travel')
    local G=require('automacros.gui')
    local saved=mock.values
    local classes={'mnk','war','clr','brd'}
    local names={'Dantea','Zeakus','Tums','Mildgyth'}
    local clients={}
    mock.values={}
    for i,class in ipairs(classes) do
        clients[i]=setup(class);clients[i].character=names[i]
    end
    local function player(i,zone)
        mock.class=classes[i]:upper()
        mock.values={['Zone.ID']=tostring(zone or 815),['Me.PctHPs']='100',
            ['Me.Standing']='TRUE',['Me.Combat']='FALSE',['Me.XTarget']='0',
            ['Me.XTarget[1].ID']='0',['Me.Casting.ID']='0',['Stick.Status']='OFF',
            ['Me.X']='100',['Me.Y']='200',['Me.Z']='5',['Group.Members']='3'}
        local slot=0
        for j,name in ipairs(names) do
            if j~=i then
                slot=slot+1;local e='Group.Member['..slot..']'
                mock.values[e..'.ID']=tostring(100+j)
                mock.values[e..'.Name']=name;mock.values[e..'.PctHPs']='100'
                mock.values[e..'.Class.ShortName']=classes[j]:upper()
            end
        end
    end
    local function issued(before,line)
        for i=before+1,#mock.commands do if mock.commands[i]==line then return true end end
        return false
    end
    local normal={}
    for i,r in ipairs(clients) do
        normal[i]=0;r.funcs.classmainloop=function() normal[i]=normal[i]+1 end
    end
    -- Every class may lead. The sender applies locally and the peer
    -- command carries its character name, not the selected NPC or target.
    for origin,leader in ipairs(clients) do
        for i,r in ipairs(clients) do
            player(i);r:dispatch('campcoords','200','100','5','815')
            if r.monk then r:set({},'AutoPull',1) end
        end
        player(origin)
        leader.gui=G.new(leader,classes[origin]);leader.gui.ready=true
        local before=#mock.commands
        leader.gui:queue('travelOn');leader:pump()
        eq(mock.actorSends[#mock.actorSends].payload.op,'travelon','send travel to group peers')
        eq(mock.actorSends[#mock.actorSends].payload.args[1],names[origin],'actor travel sender is leader')
        assert(not issued(before,'/afollow spawn '..(100+origin)),'leader never follows self')
        for i,r in ipairs(clients) do
            player(i)
            if i~=origin then
                before=#mock.commands;r:dispatch('travelon',names[origin])
                assert(issued(before,'/afollow spawn '..(100+origin)),'peer follows chosen leader')
            end
            eq(r.travel.phase,'active','travel active on every member')
            eq(r:get({},'ReturnToCamp'),0,'travel disables camp')
            eq(r:get({},'FollowToonName'),'NULL','legacy chase cannot fight travel controller')
            if r.monk then eq(r:get({},'AutoPull'),0,'travel stops monk pulls') end
            local count=normal[i];r:call('classmainloop')
            eq(normal[i],count,'normal rotation suspended while travelling')
        end
        player(origin);before=#mock.commands
        leader.gui:queue('travelOff');leader:pump()
        eq(mock.actorSends[#mock.actorSends].payload.op,'traveloff','broadcast travel off to peers')
        assert(issued(before,'/makemevisible'),'leader removes invisibility')
        for i,r in ipairs(clients) do
            player(i);before=#mock.commands
            if i~=origin then
                r:dispatch('traveloff')
                assert(issued(before,'/afollow off') and issued(before,'/makemevisible'),'peer stops follow and becomes visible')
            end
            eq(r.travel,nil,'travel mode cleared')
            eq(r:get({},'ReturnToCamp'),0,'camp stays off until explicitly set')
            if r.monk then eq(r:get({},'AutoPull'),1,'restore prior monk pull preference') end
            local count=normal[i];r:call('classmainloop');eq(normal[i],count+1,'combat rotation resumes')
        end
    end
    -- The cleric rotation is paused during travel, so the travel controller
    -- itself must dismount before starting follow, including after zoning.
    local cleric=clients[3];player(3)
    mock.values['Me.Mount.ID']='999';mock.values['Me.XTarget']='1'
    local before=#mock.commands;cleric:dispatch('travelon','Dantea')
    eq(cleric.travel.phase,'pending','mounted cleric waits for combat')
    assert(not issued(before,'/dismount'),'do not dismount during combat')
    mock.values['Me.XTarget']='0';before=#mock.commands;cleric:call('classmainloop')
    assert(issued(before,'/dismount'),'cleric dismounts upon entering travel')
    assert(not issued(before,'/afollow spawn 101'),'wait for confirmed dismount before following')
    before=#mock.commands;cleric:call('classmainloop')
    assert(not issued(before,'/dismount'),'do not spam dismount')
    mock.time=mock.time+1000;before=#mock.commands;cleric:call('classmainloop')
    assert(issued(before,'/dismount'),'retry unconfirmed dismount')
    mock.values['Me.Mount.ID']='0';before=#mock.commands;cleric:call('classmainloop')
    assert(issued(before,'/afollow spawn 101'),'follow after dismount confirmed')
    player(3,816);mock.time=mock.time+1000;mock.values['Me.Mount.ID']='999'
    before=#mock.commands;cleric:call('classmainloop')
    assert(issued(before,'/dismount'),'dismount after zoning if mounted again')
    assert(not issued(before,'/afollow spawn 101'),'never begin travel follow while mounted')
    cleric:dispatch('traveloff')

    -- Bard travel spells are the learned AAs, ordered speed then invis.
    local Obs=require('automacros.observer')
    local oldEnsure,oldRead,oldDrop=Obs.ensure,Obs.read,Obs.drop
    local observed={}
    local subscribed={}
    Obs.ensure=function(_,key,peer,query,id,multi)
        eq(query,Obs.travelQuery,'group travel uses read-only invis and XTarget observation')
        assert(multi,'multiple party observers must coexist')
        subscribed[key]=true
    end
    Obs.read=function(_,key) return observed[key] end
    Obs.drop=function(_,key) subscribed[key]=nil end
    local bard=clients[4];player(4)
    for i=1,3 do observed['travel:'..names[i]:lower()]={'autolua-travel',tostring(100+i),'815','0','TRUE',tostring(mock.time)} end
    mock.values["Me.AltAbility[Selo's Sonata].ID"]='3704'
    mock.values["Me.AltAbilityReady[Selo's Sonata]"]='TRUE'
    mock.values["Me.AltAbility[Shauri's Sonorous Clouding].ID"]='9876'
    mock.values["Me.AltAbilityReady[Shauri's Sonorous Clouding]"]='TRUE'
    before=#mock.commands;bard:dispatch('travelon','Dantea')
    assert(issued(before,'/stopsong'),'stop ordinary bard songs before travel buffs')
    mock.values['Spawn[id 103].Mount.ID']='999'
    mock.time=mock.time+1500;before=#mock.commands;Travel.tick(bard)
    assert(not issued(before,'/squelch /alt act 3704'),'wait for late mounted cleric before speed')
    assert(not issued(before,'/squelch /alt act 9876'),'do not cloud before speed')
    mock.values['Spawn[id 103].Mount.ID']='0'
    mock.values['Me.Casting.ID']='1234';mock.values['Me.Casting.Name']='War March of Dekloaz'
    mock.values['Me.Gem[War March of Dekloaz]']='2'
    mock.time=mock.time+500;before=#mock.commands;bard:call('classmainloop')
    assert(issued(before,'/stopsong') and issued(before,'/stopcast'),'cancel lingering ordinary song while travelling')
    assert(not issued(before,'/squelch /alt act 3704'),'wait for song to clear before new AA')
    mock.values['Me.Casting.ID']='0';before=#mock.commands;bard:call('classmainloop')
    assert(issued(before,'/squelch /alt act 3704'),'cast learned Selo AA first')
    assert(not issued(before,'/squelch /alt act 9876'),'do not cast Clouding in same pulse')
    mock.values['Me.Casting.ID']='9876';mock.values['Me.Casting.Name']="Shauri's Sonorous Clouding"
    before=#mock.commands;bard:call('classmainloop')
    assert(not issued(before,'/stopsong') and not issued(before,'/stopcast'),'do not interrupt travel AA cast')
    mock.values['Me.Casting.ID']='0'
    mock.time=mock.time+750;before=#mock.commands;Travel.tick(bard)
    assert(issued(before,'/squelch /alt act 9876'),'cast learned Clouding after speed')
    mock.values['Me.Invis']='TRUE';mock.time=mock.time+6000;before=#mock.commands;Travel.tick(bard)
    assert(not issued(before,'/squelch /alt act 9876'),'do not recast while already invisible')
    observed['travel:dantea'][5]='FALSE'
    observed['travel:zeakus'][4]='1'
    mock.time=mock.time+1000;before=#mock.commands;Travel.tick(bard)
    assert(not issued(before,'/squelch /alt act 9876'),'visible member does not trigger recast while another peer has XTargets')
    observed['travel:zeakus'][4]='0'
    local clericObservation=observed['travel:tums'];observed['travel:tums']=nil
    mock.time=mock.time+1000;before=#mock.commands;Travel.tick(bard)
    assert(not issued(before,'/squelch /alt act 9876'),'wait for fresh XTarget data from every living peer')
    observed['travel:tums']=clericObservation
    mock.time=mock.time+1000;before=#mock.commands;Travel.tick(bard)
    assert(issued(before,'/squelch /alt act 9876'),'refresh Clouding when another member loses invis despite bard still invisible')
    bard:dispatch('traveloff')
    eq(next(subscribed),nil,'travel off drops all travel observers')
    Obs.ensure,Obs.read,Obs.drop=oldEnsure,oldRead,oldDrop

    -- Preserve combat while a travel request waits, and resume follow
    -- across zone transitions once the leader actually reappears.
    local monk=clients[1];player(1)
    monk:dispatch('campcoords','200','100','5','815');monk:set({},'AutoPull',0)
    mock.values['Me.XTarget']='1'
    before=#mock.commands;monk:dispatch('travelon','Zeakus')
    eq(monk.travel.phase,'pending','combat defers travel movement')
    eq(monk:get({},'ReturnToCamp'),1,'do not unset combat camp mid-fight')
    assert(not issued(before,'/afollow spawn 102'),'do not follow while engaged')
    local count=normal[1];monk:call('classmainloop');eq(normal[1],count+1,'continue current fight while travel pending')
    mock.values['Me.XTarget']='0';before=#mock.commands;monk:call('classmainloop')
    assert(issued(before,'/afollow spawn 102'),'start travel once safe')
    eq(monk:get({},'ReturnToCamp'),0,'camp off after safe transition')
    mock.values['AdvPath.Following']='TRUE';mock.values['AdvPath.Monitor.ID']='102'
    mock.time=mock.time+3000;before=#mock.commands;Travel.tick(monk)
    assert(not issued(before,'/afollow spawn 102'),'do not restart an existing correct follow')
    player(1,816);mock.values['Group.Member[1].OtherZone']='TRUE'
    before=#mock.commands;Travel.tick(monk)
    assert(not issued(before,'/afollow spawn 102'),'wait when leader is in another zone')
    mock.values['Group.Member[1].OtherZone']='FALSE';mock.values['Group.Member[1].ID']='202'
    before=#mock.commands;Travel.tick(monk)
    assert(issued(before,'/afollow spawn 202'),'reacquire leader after zoning')
    monk:dispatch('traveloff')
    eq(monk:get({},'AutoPull'),0,'do not enable a previously disabled puller')
    eq(Travel.on(monk,'Stranger'),false,'reject a non-group leader')
    mock.values=saved
    print('PASS group travel from every class, persistent follow, cleric dismount, bard AA-only sequencing, combat deferral and travel off')
end
