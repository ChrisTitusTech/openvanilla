-- AutoLua config window. ImGui callbacks only read state and enqueue changes;
-- commands and INI writes execute on the normal Lua runtime coroutine.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO = tlo.TLO
local Quests = require('automacros.quests')
local Camp = require('automacros.camp')
local Named = require('automacros.named')
local G = {}
G.__index = G

local common = {
    {'UseMelee', 'Auto melee', 'toggle'},
    {'ReturnToCamp', 'Return to camp', 'toggle'},
    {'AutoCampRadius', 'Camp radius', 'number', 20, 100},
    {'AutoAssistAt', 'Assist at target HP (%)', 'number', 0, 100},
    {'UseFellowship', 'Use fellowship on death', 'toggle'},
    {'InstantRelease', 'Instant release on death', 'toggle'},
    {'acverbose', 'Verbose notifications', 'toggle'},
    {'LogDetail', 'Detailed log (every request and sample)', 'toggle'},
    {'LoopDelay', 'Loop delay (ms)', 'number', 10, 100},
}
local classes = {
    war = {},
    mnk = {
        {'AutoPull', 'Auto pull', 'toggle'},
        {'MonkUseAbilities', 'Monk combat and recovery abilities', 'toggle'},
        {'MonkAutoFD', 'Emergency feign death', 'toggle'},
        {'MonkEmergencyFDHP', 'Emergency feign HP (%)', 'number', 20, 70},
        {'PullRadius', 'Pull radius (units)', 'number', 50, 10000},
        {'PullZRadius', 'Vertical pull radius (units)', 'number', 10, 350},
        {'PullBlockedStandoff', 'Closest approach to a mob with no line of sight (units)', 'number', 50, 250},
        {'PullMinHP', 'Minimum monk/group HP (%)', 'number', 50, 100},
        {'PullMinEndurance', 'Minimum endurance (%)', 'number', 0, 100},
        {'PullMinHealerMana', 'Minimum healer mana (%)', 'number', 0, 100},
        {'PullMinTankEndurance', 'Minimum tank endurance (%)', 'number', 0, 100},
        {'PullRequireNamedDefense', 'Wait for named-pull defensive AAs', 'toggle'},
    },
    brd = {
        {'UseSlow', 'Slow', 'toggle'},
        {'UseMez', 'Mesmerize', 'toggle'},
        {'BringYourOwnSpells', 'Bring your own spells', 'toggle'},
    },
    clr = {
        {'AutoRez', 'Auto resurrection', 'toggle'},
        {'usepromheals', 'Promised heals', 'toggle'},
        {'DivineBuffOn', 'Divine buff', 'toggle'},
        {'usedruid', 'Use druid buffs', 'toggle'},
        {'BringYourOwnSpells', 'Bring your own spells', 'toggle'},
        {'NoCures', 'Disable cures / affected heals (session only)', 'toggle'},
        {'pethealpoint', 'Pet heal HP (%)', 'number', 0, 100},
        {'tbmhealpoint', 'TBM heal HP (%)', 'number', 0, 100},
        {'raidhealpoint', 'Raid heal HP (%)', 'number', 0, 100},
        {'Manatonuke', 'Nuke mana (%)', 'number', 20, 100},
        {'mountitem', 'Mount item', 'text'},
    },
}
local names = {war='Warrior', brd='Bard', clr='Cleric', mnk='Monk'}
-- Read-only scope for the per-frame draw path; avoids a table per lookup.
local none = {}

function G.new(r, class)
    local self = setmetatable({r=r, class=class, open=true, ready=false, loaded=false,
        phase='Starting AutoLua', started=mq.gettime(), settingsOpen=false,
        fields={}, drafts={}, excludeDraft='', message='Changes apply to this character only.'}, G)
    for _,group in ipairs({common, assert(classes[class])}) do
        for _,field in ipairs(group) do self.fields[field[1]]=field end
    end
    return self
end

function G:setPhase(phase)
    self.phase=phase
    self.r:log('Startup: '..phase..' ('..math.floor(mq.gettime()-self.started)..' ms)')
end

function G:queue(key, value)
    self.r:enqueue('@gui', key, value)
end

function G:apply(key, value)
    local r = self.r
    if not self.ready then return end
    local field = self.fields[key]
    if field then
        local old = r:get({},key)
        if old == nil then return end
        if field[3]=='toggle' then
            if type(value)~='boolean' then return end
            local wanted=value and 1 or 0
            if old==wanted then return end
            if key=='ReturnToCamp' then
                Camp.setReturn(r,value)
            elseif key=='LogDetail' then
                r:set({},key,wanted)
                r:call('setini','General',key,'int',tostring(wanted))
            elseif key=='usepromheals' or key=='DivineBuffOn' then
                -- Preserve the legacy toggle's shared-gem allocation, including
                -- the case where the other spell is not memorized.
                local other=key=='usepromheals' and 'DivineBuff' or 'promheal'
                local gem=key=='usepromheals' and 'promgem' or 'divinegem'
                local slots=r:get({},'spellslots')
                local occupied=tlo.num(TLO.Me.Gem(tlo.text(r:get({},other)))())
                r:set({},gem,occupied==slots and slots-1 or slots)
                r:set({},key,wanted)
            elseif key=='NoCures' then
                r:set({},key,wanted)
            else
                r:call('bind_togglevariable',key,tostring(wanted))
            end
        elseif field[3]=='number' then
            if type(value)~='number' or value~=math.floor(value) or value<field[4] or value>field[5] then
                self.message='Invalid value for '..field[2]
                return
            end
            if key=='AutoCampRadius' then
                r:dispatch('campradius',tostring(value))
            else
                r:set({},key,value)
                if key=='AutoAssistAt' or key=='LoopDelay' then
                    -- Loaded by all classes but omitted by legacy inichanges.
                    r:call('setini','General',key,'int',tostring(value))
                end
            end
        elseif field[3]=='text' then
            -- Keep names literal through the existing MQ INI adapter.
            if type(value)~='string' or #value>200 or not value:match('^[%w %p]+$')
                or value:find('["$;{}%[%],\\]') or not value:match('%S') then
                self.message='Enter a name without command or INI delimiters.'
                return
            end
            r:set({},key,value)
        end
        if key~='NoCures' and key~='AutoAssistAt' and key~='LogDetail' and key~='LoopDelay' then
            r:set({},'changetoini',1)
        end
    elseif key=='groupCampHere' then
        r:dispatch('groupcamphere')
    elseif key=='groupCampOff' then
        r:dispatch('groupcampoff')
    elseif key=='killLast' then
        require('automacros.coordination').groupKillLast(r,value)
    elseif key=='travelOn' then
        r:dispatch('grouptravelon')
    elseif key=='travelOff' then
        r:dispatch('grouptraveloff')
    elseif key=='questMode' then
        Quests.setMode(r,value)
    elseif key=='questSelect' then
        Quests.select(r,value)
    elseif key=='mimicMode' then
        local err=Quests.setMimic(r,value)
        if err then self.message=err;return end
    elseif key=='newTank' and self.class=='clr' then
        r:dispatch('newtank')
    elseif key=='quietTarget' and self.class=='clr' then
        local id=tlo.num(TLO.Spawn('id '..tlo.str(TLO.Target.ID())..' group').ID())
        if id<=0 then
            self.message='Select a group member for Quiet Miracle.'
            return
        end
        r:set({},'qmtarget',id)
        r:set({},'changetoini',1)
    elseif key=='clearQuietTarget' and self.class=='clr' then
        r:set({},'qmtarget',0)
        r:set({},'changetoini',1)
    elseif (key=='addExclusion' or key=='removeExclusion') and self.class=='mnk' then
        local adding=key=='addExclusion'
        local err=r:call('editpullexclusions',adding and 'add' or 'remove',value)
        if err then self.message=err;return end
        if adding and self.excludeDraft==value then self.excludeDraft='' end
        if r:get({},'changetoini')==1 then r:call('inichanges') end
        self.message=adding and 'NPC exclusion added.' or 'NPC exclusion removed.'
        return
    elseif key=='stop' or key=='reload' then
        if r:get({},'changetoini')==1 then r:call('inichanges') end
        if key=='reload' then
            r:stop(true)
        else
            r:dispatch('stop')
        end
        return
    else
        return
    end
    if r:get({},'changetoini')==1 then r:call('inichanges') end
    self.message='Applied: '..(field and field[2] or key)
end

function G:drawField(imgui, field)
    local key,label,kind=field[1],field[2],field[3]
    local value=self.r:get(none,key)
    if value==nil then return end
    if kind=='toggle' then
        local nextValue,changed=imgui.Checkbox(label,value~=0)
        if changed then self:queue(key,nextValue) end
        return
    end
    local draft=self.drafts[key]
    if not draft or draft.source~=value then
        draft={source=value,value=value}
        self.drafts[key]=draft
    end
    imgui.PushID(key)
    imgui.SetNextItemWidth(110)
    if kind=='number' then
        draft.value=imgui.SliderInt('##value',draft.value,field[4],field[5])
    else
        draft.value=imgui.InputText('##value',draft.value)
    end
    imgui.SameLine()
    imgui.Text(label)
    imgui.SameLine()
    if imgui.Button('Apply') then self:queue(key,draft.value) end
    imgui.PopID()
end

function G:drawExclusions(imgui)
    local names=self.r.monk and self.r.monk.excludedNames or {}
    imgui.Text('Excluded NPC names')
    imgui.TextWrapped('Case-insensitive name matches; enter a full name or part of a name.')
    imgui.SetNextItemWidth(-75)
    self.excludeDraft=imgui.InputText('##npc-exclusion',self.excludeDraft)
    imgui.SameLine()
    if imgui.Button('Add') then self:queue('addExclusion',self.excludeDraft) end
    if #names==0 then imgui.Text('None') end
    for i,name in ipairs(names) do
        imgui.PushID('npc-exclusion-'..i)
        if imgui.Button('Remove') then self:queue('removeExclusion',name) end
        imgui.SameLine()
        imgui.TextWrapped(name)
        imgui.PopID()
    end
end

function G:drawQuests(imgui)
    local q=self.r.quests or {tasks={},rows={}}
    imgui.Separator();imgui.Text('Quests')
    if imgui.Button(q.mode and 'Quest Mode: ON' or 'Quest Mode: OFF') then self:queue('questMode',not q.mode) end
    imgui.SameLine()
    if imgui.Button(q.mimic and 'Mimic Mode: ON' or 'Mimic Mode: OFF') then self:queue('mimicMode',not q.mimic) end
    imgui.TextWrapped('MQ2GroupInfo | Mirrors host targeting, hails and dialogue.')
    if q.mimic then imgui.TextWrapped('Mimic stops after the group accepts the new quest.') end
    imgui.Separator();imgui.Text('Current quest')
    local task=q.current
    if #q.tasks>1 and imgui.Combo then
        local titles,index={},1
        for i,item in ipairs(q.tasks) do titles[i]=item.title;if task and item.id==task.id then index=i end end
        local selected,changed=imgui.Combo('##current-quest',index,titles)
        if changed and q.tasks[selected] then self:queue('questSelect',q.tasks[selected].id) end
    elseif task then imgui.TextWrapped(task.title)
    else imgui.TextWrapped(q.unavailable and 'Quest journal unavailable' or 'No active quest') end
    if task then
        if task.step>0 then
            imgui.TextWrapped(string.format('Step %d of %d | %s',task.step,math.max(task.step,task.total or 0),
                task.instruction~='NULL' and task.instruction or 'Current objective'))
            imgui.Text(string.format('Host progress: %d / %d',task.current,task.required))
        elseif task.step==0 then imgui.TextWrapped('All required objectives complete')
        else imgui.TextWrapped('Quest progress unavailable') end
    end
    -- Quest Mode Off removes the entire party section, not just its colors.
    if not q.mode then return end
    imgui.Text(string.format('Group quest tracker | %d of %d READY',q.readyCount or 0,#q.rows))
    if imgui.BeginTable and imgui.BeginTable('##quest-party',3) then
        imgui.TableSetupColumn('Character');imgui.TableSetupColumn('Current step');imgui.TableSetupColumn('Status');imgui.TableHeadersRow()
        for _,row in ipairs(q.rows) do
            imgui.TableNextRow();imgui.TableSetColumnIndex(0);imgui.Text(row.name)
            imgui.TableSetColumnIndex(1);imgui.TextWrapped(row.step)
            imgui.TableSetColumnIndex(2)
            if row.ready then imgui.TextColored(0.45,0.87,0.51,1,'READY')
            else imgui.TextColored(1,0.45,0.48,1,'MISSING') end
        end
        imgui.EndTable()
    end
end

function G:draw(imgui)
    if not self.open then return end
    local sizeMode=tostring(self.settingsOpen)..tostring(self.ready)
    if self.sizeMode~=sizeMode then
        imgui.SetNextWindowSize(430,self.settingsOpen and 520 or (self.ready and (self.class=='clr' and 125 or 100) or 155),ImGuiCond.Always or ImGuiCond.FirstUseEver)
        self.sizeMode=sizeMode
    end
    local visible
    self.open,visible=imgui.Begin('AutoLua - '..self.r.character..'###AutoLuaConfig',self.open)
    if visible then
        imgui.Text(names[self.class]..' | '..(self.ready and 'Running' or 'Starting'))
        if not self.ready then
            imgui.TextWrapped(self.phase)
            imgui.Text(string.format('Starting for %.1f seconds', (mq.gettime()-self.started)/1000))
        end
        if self.loaded then
            if not self.ready then
                imgui.TextWrapped('Settings loaded. Controls will unlock after setup.')
                imgui.BeginDisabled()
            end
            local leader=self.r.travel and self.r.travel.leader or self.r:get(none,'FollowToonName') or 'None'
            if leader=='NULL' or leader=='NULLNULLNULLNULLNULL' then leader='None' end
            imgui.Text('Follow: '..leader)
            if imgui.Button('Camp here') then self:queue('groupCampHere') end
            imgui.SameLine()
            if imgui.Button(self.r.travel and 'Travel: ON' or 'Travel: OFF') then
                self:queue(self.r.travel and 'travelOff' or 'travelOn')
            end
            imgui.SameLine()
            if imgui.Button('Kill Last') then self:queue('killLast',tlo.num(TLO.Target.ID())) end
            imgui.SameLine()
            if imgui.Button(self.settingsOpen and 'Less' or 'Settings') then self.settingsOpen=not self.settingsOpen end
            if self.class=='clr' then
                local enabled=self.r:get(none,'UseMelee')==1
                if imgui.Button(enabled and 'Auto Melee: ON' or 'Auto Melee: OFF') then
                    self:queue('UseMelee',not enabled)
                end
            end
            if self.settingsOpen then
            imgui.TextWrapped(self.message)
            imgui.Separator()
            imgui.Text('General')
            for _,field in ipairs(common) do self:drawField(imgui,field) end
            local follow=self.r:get(none,'FollowToonName') or 'NULL'
            if follow=='NULLNULLNULLNULLNULL' or follow=='NULL' then follow='None' end
            if self.r.travel then
                follow=self.r.travel.leader:lower()==self.r.character:lower() and 'Leading group' or self.r.travel.leader
            end
            imgui.Separator()
            imgui.Text('Movement | Following: '..follow)
            if self.r.travel then
                local t=self.r.travel
                imgui.TextWrapped((t.phase=='pending' and 'Travel waiting for combat to clear | ' or 'Travel mode | ')..'Leader: '..t.leader)
            end
            imgui.Text(string.format('Camp Y %.1f X %.1f Z %.1f', self.r:get(none,'AutoCampY') or 0,
                self.r:get(none,'AutoCampX') or 0, self.r:get(none,'AutoCampZ') or 0)..(self.r:get(none,'ReturnToCamp')==1 and '' or ' (return paused)'))
            if self.r.pendingCamp then imgui.TextWrapped('Camp change accepted; return movement waits until safe.') end
            if imgui.Button('Set Group Camp Here') then self:queue('groupCampHere') end
            imgui.SameLine()
            if imgui.Button('Camp off') then self:queue('groupCampOff') end
            if imgui.Button('Travel Mode On') then self:queue('travelOn') end
            imgui.SameLine()
            if imgui.Button('Travel Mode Off') then self:queue('travelOff') end
            self:drawQuests(imgui)
            if self.class~='war' then
                imgui.Separator()
                imgui.Text(names[self.class]..' settings')
                for _,field in ipairs(classes[self.class]) do self:drawField(imgui,field) end
                if self.class=='mnk' then
                    self:drawExclusions(imgui)
                    imgui.TextWrapped(self.r.monk and self.r.monk.status or 'Set Group Camp Here first.')
                    if self.r.monk and self.r.monk.lastAbility then
                        imgui.TextWrapped('Last confirmed ability: '..self.r.monk.lastAbility)
                    end
                    imgui.TextWrapped('Burns: named targets or 3+ mobs in camp.')
                    imgui.TextWrapped('Set Group Camp Here, then enable Auto pull. MQ2Nav needs a loaded zone mesh. MQ2Melee stays disabled while AutoLua is running.')
                else
                    imgui.TextWrapped('Bring your own spells applies to spell setup on restart.')
                end
                imgui.TextWrapped('Named checks: '..Named.source())
                if self.class=='brd' and self.r.bardEmergency then imgui.TextWrapped('EMERGENCY: '..self.r.bardEmergency) end
                if self.class=='clr' then
                    if self.r.clericHealingReason then imgui.TextWrapped('Healing only: '..self.r.clericHealingReason) end
                    if self.r.clericMeleeStatus then imgui.TextWrapped('Melee: '..self.r.clericMeleeStatus) end
                    imgui.TextWrapped('Auto melee: healing first, routine trash only. Requires an equipped summoned cleric hammer; other weapons disable melee. Vow is not used.')
                    imgui.Text('Quiet Miracle target ID: '..tostring(self.r:get(none,'qmtarget') or 0))
                    if imgui.Button('Set Quiet Miracle target') then self:queue('quietTarget') end
                    imgui.SameLine()
                    if imgui.Button('Clear') then self:queue('clearQuietTarget') end
                    if imgui.Button('Refresh tank / use selected fallback') then self:queue('newTank') end
                end
            end
            imgui.Separator()
            if imgui.Button('Stop AutoLua') then self:queue('stop') end
            imgui.SameLine()
            if imgui.Button('Reload AutoLua') then self:queue('reload') end
            end -- expanded settings
            if not self.ready then imgui.EndDisabled() end
            if self.settingsOpen then
                imgui.SameLine()
                if imgui.Button('Hide') then self.open=false end
            end
        end
    end
    imgui.End()
end

function G.attach(r,class)
    local gui=G.new(r,class)
    local imgui=require('ImGui')
    mq.imgui.init('AutoLuaConfig',function() gui:draw(imgui) end)
    return gui
end

return G
