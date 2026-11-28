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
    local mailbox=r.actor;Bus.stop(r);eq(mailbox.closed,true,'unregister on teardown')
    mock.values=saved
    print('PASS Actors validated group receiver, typed snapshots and controls, late reply rejection, lifecycle')
end
