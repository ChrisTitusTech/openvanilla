return function(setup,mock,eq)
    local Class=require('automacros.brd')
    local saved,time=mock.values,mock.time
    local function issued(start,line)
        for i=start+1,#mock.commands do if mock.commands[i]==line then return true end end
        return false
    end
    -- Exercise the actual class loop, focus selection, CC and song scheduler.
    -- Coordinates deliberately put both XTargets outside the saved camp.
    for _,camp in ipairs({0,1}) do
        for _,melee in ipairs({0,1}) do
            for _,mez in ipairs({0,1}) do
                mock.values={}
                local r=setup('brd')
                mock.values={['Zone.ID']='116',['Me.ID']='10',['Me.Standing']='TRUE',
                    ['Me.PctHPs']='100',['Me.PctMana']='100',['Me.PctEndurance']='100',
                    ['Me.CurrentMana']='10000',['Me.XTarget']='2',['Me.XTargetSlots']='10',
                    ['Me.XTarget[1].ID']='100',['Me.XTarget[5].ID']='200',
                    ['Me.Combat']='FALSE',['Target.ID']='100',['Target.MaxRangeTo']='20',
                    ['Stick.Status']='OFF',['Me.State.NotEqual[FEIGN]']='TRUE'}
                for _,id in ipairs({100,200}) do
                    local prefix='Spawn[id '..id..'].'
                    for key,value in pairs({Type='NPC',PctHPs=id==100 and '50' or '100',
                        Distance='20',Distance3D='20',LineOfSight='TRUE',Level='105',
                        Y='500',X='500',Z='0'}) do
                        mock.values[prefix..key]=value
                    end
                    mock.values[prefix..'TargetOfTarget.ID']='20'
                end
                r:set({},'ReturnToCamp',camp);r:set({},'AutoCampZone',116)
                r:set({},'AutoCampY',0);r:set({},'AutoCampX',0);r:set({},'AutoCampZ',0)
                r:set({},'UseMelee',melee);r:set({},'UseMez',mez);r:set({},'UseSlow',0)
                r:set({},'AutoAssistAt',98);r:set({},'castready',0)
                r:set({},'mezsong','Test Mez');r:set({},'song3','Test Aria')
                for _,spell in ipairs({'Test Mez','Test Aria'}) do
                    mock.values['Me.Gem['..spell..']']='7'
                    mock.values['Me.GemTimer['..spell..'].Raw']='0'
                    mock.values['Spell['..spell..'].Mana']='0'
                    mock.values['Spell['..spell..'].Range']='200'
                    mock.values['Spell['..spell..'].MyCastTime.Raw']='2850'
                end
                local songs={}
                r.funcs.songqueue=function(_,spell)
                    songs[#songs+1]=spell
                    r:set({},'castready',34)
                end
                local before=#mock.commands
                local sawMez=false
                for pulse=1,80 do
                    -- Simulate client target/attack responses between pulses.
                    local start=#mock.commands
                    Class.classmainloop(r)
                    for i=start+1,#mock.commands do
                        local command=mock.commands[i]
                        local id=command:match('^/squelch /target id (%d+)$')
                        if id then mock.values['Target.ID']=id end
                        if command=='/squelch /attack on' then mock.values['Me.Combat']='TRUE' end
                        if command=='/squelch /attack off' then mock.values['Me.Combat']='FALSE' end
                    end
                    if songs[#songs]=='Test Mez' then
                        sawMez=true
                        mock.values['Target.Mezzed.SpellID']='999'
                        mock.values['Target.Mezzed.Duration.Raw']='60000'
                    end
                    r:set({},'castready',0)
                    mock.time=mock.time+500
                end
                local label='camp='..camp..' melee='..melee..' mez='..mez
                if camp==0 and melee==1 and mez==1 then for i=before+1,#mock.commands do print('DEBUG '..mock.commands[i]) end end
                eq(issued(before,'/squelch /attack on'),melee==1,label..' melee follows toggle outside camp')
                eq(sawMez,mez==1,label..' XTarget add mez follows toggle outside camp')
                local support=0
                for _,spell in ipairs(songs) do if spell=='Test Aria' then support=support+1 end end
                assert(support>=2,label..' repeatedly maintains core group songs')
                assert(not r.campMovement,label..' no combat camp return')
                -- Idle support also runs with camp enabled or disabled.
                mock.values['Me.XTarget']='0';mock.values['Me.XTarget[1].ID']='0'
                mock.values['Me.XTarget[5].ID']='0';mock.values['Me.Combat']='FALSE'
                mock.values['Me.Y']='0';mock.values['Me.X']='0';mock.values['Me.Z']='0'
                r.bardCC=nil;r.bardControl={};r:set({},'castready',0)
                local prior=#songs
                mock.time=mock.time+5000
                Class.classmainloop(r)
                eq(songs[prior+1],'Test Aria',label..' downtime support follows existing song rules')
                -- Disabling melee while attacking must release both attack and stick.
                mock.values['Me.Combat']='TRUE';mock.values['Stick.Status']='ON'
                r:set({},'UseMelee',0);r.bardCC=nil
                before=#mock.commands
                require('automacros.bard').engageFocus(r,{id=100,hp=50,dist=20})
                assert(issued(before,'/squelch /attack off') and issued(before,'/stick off'),label..' melee off releases movement')
            end
        end
    end
    mock.values=saved;mock.time=time
    print('PASS bard class loop camp on/off, melee on/off, mez on/off and core support')
end
