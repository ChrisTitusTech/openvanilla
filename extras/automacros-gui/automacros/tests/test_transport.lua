-- Exercise the real receiving handler and asynchronous observation lifetime.
return function(setup,mock,eq)
    local Bus=require('automacros.transport')
    local Obs=require('automacros.observer')
    local saved=mock.values
    mock.values={['Group.Members']='2',['Group.Member[1].Name']='Zeakus',
        ['Group.Member[2].Name']='Dantea',['EverQuest.Server']='erollisi',
        ['Me.ID']='101',['Zone.ID']='815',['Me.PctHPs']='42',
        ['Me.Combat']='FALSE',['Me.XTarget']='0',['Time.MillisecondsSinceEpoch']='1700000000000'}
    local r=setup('clr');r.character='Tums'
    local function receive(p,name,srv)
        local response
        p.version=1
        r.actor.handler({content=p,sender={character=name or 'Zeakus',server=srv or 'erollisi'},reply=function(_,v) response=v end})
        return response
    end
    local response=receive({kind='snapshot',query=Obs.hpQuery})
    eq(response.kind,'snapshot','native receiver returns a typed response')
    eq(response.fields[2],'101','authoritative local identity')
    eq(response.fields[3],'42','authoritative local HP')
    eq(receive({kind='snapshot',query='Me.Name'}).kind,'unavailable','arbitrary remote TLO rejected')
    mock.values['Me.Zoning']='TRUE'
    eq(receive({kind='snapshot',query=Obs.hpQuery}).kind,'unavailable','zoning is unavailable, not stale success')
    mock.values['Me.Zoning']='FALSE'
    mock.values['Me.BuffDuration[Promised Rehabilitation Rk. II].Raw']='9000'
    eq(receive({kind='buff',spell='Promised Rehabilitation Rk. II'}).value,'9000','read only local buff duration')
    eq(receive({kind='buff',spell='x].Raw}${Me.Name'}).kind,'unavailable','malformed buff request rejected')
    local camp={kind='control',op='campcoords',args={200,100,5,815}}
    eq(receive(camp,'Outsider').kind,'unavailable','non-group sender rejected')
    eq(receive(camp,'Zeakus','other').kind,'unavailable','wrong server rejected')
    eq(receive(camp,'Tums').kind,'unavailable','no duplicate local control')
    eq(receive({kind='control',op='travelon',args={'Dantea'}}).kind,'unavailable','cannot impersonate travel leader')
    eq(receive({kind='control',op='campcoords',args={0/0,100,5,815}}).kind,'unavailable','malformed coordinates rejected')
    eq(receive({kind='control',op='not-a-command',args={}}).kind,'unavailable','unknown command rejected')
    eq(receive({kind='control',op='campcoords'}).kind,'unavailable','coordinates remain required')
    eq(receive({kind='control',op='travelon'}).kind,'unavailable','travel leader remains required')
    eq(receive({kind='control',op='campoff',args='bad'}).kind,'unavailable','invalid camp off arguments rejected')
    eq(receive({kind='control',op='campoff',args={1}}).kind,'unavailable','unexpected positional argument rejected')
    for _,args in ipairs({{901},{901,815,1},{-1,815},{1.5,815},{901,0},{'901',815},{0/0,815}}) do
        eq(receive({kind='control',op='killlast',args=args}).kind,'unavailable','invalid Kill Last wire arguments rejected')
    end
    eq(receive({kind='control',op='killlast',args={901,815}},'Outsider').kind,'unavailable','outsider cannot change kill priority')
    eq(#r.queue,0,'rejected messages leave runtime queue untouched')
    eq(receive(camp).kind,'ack','valid camp request acknowledged')
    eq(#r.queue,1,'actor handler enqueues instead of yielding')
    r:pump();eq(r:get({},'AutoCampY'),200,'valid actor camp applies exact anchor')
    eq(r:get({},'ReturnToCamp'),1,'valid actor camp enables return')
    local previous=r.actor.send
    local callbacks={}
    function r.actor:send(address,p,cb) callbacks[#callbacks+1]=cb end
    local function reply(cb,hp,name,epoch)
        cb(0,{sender={character=name or 'Zeakus',server='erollisi'},content={version=1,kind='snapshot',query=Obs.hpQuery,
            fields={Obs.hpQuery,'123',tostring(hp),epoch or mock.values['Time.MillisecondsSinceEpoch']}}})
    end
    Obs.dropAll(r);Obs.ensure(r,'tankHP','Zeakus',Obs.hpQuery,123)
    eq(#callbacks,1,'first request')
    eq(Obs.read(r,'tankHP'),nil,'no first reply yet')
    mock.time=mock.time+600;Obs.read(r,'tankHP');eq(#callbacks,1,'one pending request at a time')
    mock.time=mock.time+1500;Obs.read(r,'tankHP');eq(#callbacks,2,'retry after bounded pending deadline')
    reply(callbacks[1],1);eq(Obs.read(r,'tankHP'),nil,'late superseded response ignored')
    reply(callbacks[2],42);eq(Obs.read(r,'tankHP')[3],'42','latest reply accepted')
    mock.time=mock.time+600;Obs.read(r,'tankHP');reply(callbacks[3],1,'Dantea')
    eq(Obs.read(r,'tankHP'),nil,'different sender cannot supply requested state')
    mock.time=mock.time+600;Obs.read(r,'tankHP');Obs.drop(r,'tankHP');reply(callbacks[4],1)
    eq(Obs.read(r,'tankHP'),nil,'late response after observer removal ignored')
    r.actor.send=previous
    for _,op in ipairs({'campoff','traveloff','mimicoff'}) do
        eq(receive({kind='control',op=op}).kind,'ack',op..' accepts serialized empty arguments')
        eq(receive({kind='control',op=op,args={}}).kind,'ack',op..' accepts explicit empty arguments')
        eq(receive({kind='control',op=op,args={extra=true}}).kind,'unavailable','unexpected named argument rejected')
    end
    r:pump()
    local mailbox=r.actor;Bus.stop(r);eq(mailbox.closed,true,'unregister on teardown')

    -- Deliver the real GUI broadcast through the receiving handler on all
    -- four clients. Native Actors omits empty tables during serialization.
    local G=require('automacros.gui')
    local clients={}
    local function roster(client)
        mock.values['Group.Members']='3'
        local slot=0
        for name in pairs(clients) do
            if name~=client.character then
                slot=slot+1;mock.values['Group.Member['..slot..'].Name']=name
            end
        end
    end
    for name,class in pairs({Dantea='mnk',Zeakus='war',Tums='clr',Mildgyth='brd'}) do
        local client=setup(class);client.character=name
        client.gui=G.new(client,class);client.gui.ready=true
        clients[name]=client
    end
    for _,origin in pairs(clients) do
        for _,client in pairs(clients) do
            client:dispatch('campcoords','200','100','5','815')
            eq(client:get({},'ReturnToCamp'),1,'camp enabled before group off')
        end
        local delivered={}
        local originalSend=origin.actor.send
        function origin.actor:send(address,p,callback)
            eq(p.op,'campoff','GUI broadcasts camp off')
            eq(next(p.args),nil,'no arguments sent')
            local peer=assert(clients[address.character]);assert(peer~=origin)
            assert(not delivered[peer.character],'no duplicate peer delivery')
            delivered[peer.character]=true
            roster(peer)
            peer.actor.handler({content={version=p.version,kind=p.kind,op=p.op},
                sender={character=origin.character,server=address.server},reply=function(_,reply)
                    eq(reply.kind,'ack','serialized camp off accepted by '..peer.character)
                    roster(origin)
                    callback(0,{sender={character=peer.character,server=address.server},content=reply})
                end})
            roster(origin)
        end
        roster(origin)
        origin.gui:queue('groupCampOff');origin:pump()
        origin.actor.send=originalSend
        for name,client in pairs(clients) do
            if client~=origin then assert(delivered[name],'camp off missing peer '..name) end
            roster(client);client:pump()
            eq(client:get({},'ReturnToCamp'),0,'camp off disables '..name)
            eq(client.pendingCamp,nil,'camp off clears pending camp')
            if client.monk then eq(client.monk.camp,nil,'camp off clears monk pull anchor') end
            client:call('inichanges')
            eq(mock.ini['General/ReturnToCamp'],'0','camp off persists on '..name)
        end
    end
    local Travel=require('automacros.travel')
    -- Both public stop routes must reach everyone, including when the
    -- issuer is already off. Deliver the serialized Actors message and
    -- ensure recipients apply it without broadcasting another group stop.
    for _,origin in pairs(clients) do
        for _,route in ipairs({'command','gui','already-off'}) do
            for _,client in pairs(clients) do
                roster(client);assert(Travel.on(client,origin.character))
                assert(client.travel,'travel enabled before group stop')
            end
            if route=='already-off' then Travel.off(origin) end
            local delivered,originalSends={},{}
            for _,client in pairs(clients) do
                local receiver=client
                originalSends[receiver]=receiver.actor.send
                function receiver.actor:send(address,p,callback)
                    eq(receiver,origin,'receiving travel off must not rebroadcast')
                    eq(p.op,'traveloff','public stop broadcasts travel off')
                    eq(next(p.args),nil,'travel stop has no arguments')
                    local peer=assert(clients[address.character]);assert(peer~=origin)
                    assert(not delivered[peer.character],'no duplicate travel stop')
                    delivered[peer.character]=true
                    roster(peer)
                    peer.actor.handler({content={version=p.version,kind=p.kind,op=p.op},
                        sender={character=origin.character,server=address.server},reply=function(_,reply)
                            eq(reply.kind,'ack','serialized travel stop accepted')
                            roster(origin)
                            callback(0,{sender={character=peer.character,server=address.server},content=reply})
                        end})
                    roster(origin)
                end
            end
            roster(origin)
            if route=='gui' then origin.gui:queue('travelOff');origin:pump()
            else origin:dispatch('traveloff') end
            for name,client in pairs(clients) do
                if client~=origin then assert(delivered[name],'travel stop missing peer '..name) end
                roster(client);client:pump()
                eq(client.travel,nil,'travel off clears '..name..' via '..route)
                eq(client:get({},'FollowToonName'),'NULL','travel off clears follow on '..name)
            end
            for client,send in pairs(originalSends) do client.actor.send=send end
        end
    end
    mock.values=saved
    print('PASS Travel off from every class command and GUI reaches all Actors clients without rebroadcast')
    print('PASS Camp off from every class GUI reaches all four Actors clients and persists')
    print('PASS Actors validated group receiver, typed snapshots and controls, late reply rejection, lifecycle')
end
