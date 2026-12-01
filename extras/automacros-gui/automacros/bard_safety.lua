-- Pull handoff and emergency escape. Keep song hate off unsecured pulls.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO, number = tlo.TLO, tlo.number
local Observer = require('automacros.observer')
local M = {}

local function stopActions(runtime)
    if TLO.Me.Combat() then runtime:command({}, '/squelch /attack off') end
    if TLO.Stick.Active() or TLO.Stick.Status() == 'ON' then runtime:command({}, '/stick off') end
    if number(TLO.Me.Casting.ID()) > 0 then runtime:command({}, '/stopcast') end
    runtime:set({}, 'castready', 0)
end

local function tankId()
    local assigned = number(TLO.Group.MainTank.ID())
    local fallback
    for index = 1, math.min(5, number(TLO.Group.Members())) do
        local member = TLO.Group.Member(index)
        local class = member.Class.ShortName()
        local id = number(member.ID())
        if id > 0 and number(member.PctHPs()) > 0 and not member.OtherZone() and
            not member.Offline() and (class == 'WAR' or class == 'PAL' or class == 'SHD') then
            if id == assigned then return id end
            if not fallback or class == 'WAR' then fallback = id end
        end
    end
    return fallback
end

function M.inCamp(runtime, id)
    local y = tonumber(TLO.Spawn('id ' .. id).Y())
    local x = tonumber(TLO.Spawn('id ' .. id).X())
    local z = tonumber(TLO.Spawn('id ' .. id).Z())
    local cy = tonumber(runtime:get({}, 'AutoCampY'))
    local cx = tonumber(runtime:get({}, 'AutoCampX'))
    local cz = tonumber(runtime:get({}, 'AutoCampZ'))
    if not (y and x and z and cy and cx and cz) then return false end
    local radius = runtime:get({}, 'AutoCampRadius') or 60
    return (y-cy)^2 + (x-cx)^2 + (z-cz)^2 <= radius^2
end

-- Remote monk hate detects the return before mobs reach the bard's XTarget.
local function incomingPull(runtime)
    local incoming = false
    for index = 1, math.min(5, number(TLO.Group.Members())) do
        local member = TLO.Group.Member(index)
        if member.Class.ShortName() == 'MNK' and not member.OtherZone() and not member.Offline() then
            local id, name = number(member.ID()), member.Name()
            if id > 0 and name and name ~= '' then
                Observer.ensure(runtime, 'bardPull', name, Observer.assistQuery, id)
                local snapshot = Observer.read(runtime, 'bardPull')
                incoming = snapshot and (tonumber(snapshot[5]) or 0) > 0 or member.Aggressive() == true
                return incoming, snapshot and tonumber(snapshot[3]) or 0, id
            end
        end
    end
    return incoming, 0, 0
end

function M.hold(runtime, focus, enemies)
    -- Pausing automatic camp movement does not disable pull handoff safety.
    if runtime:get({}, 'AutoCampZone') ~= number(TLO.Zone.ID()) or
        not tonumber(runtime:get({}, 'AutoCampY')) or not tonumber(runtime:get({}, 'AutoCampX')) or
        not tonumber(runtime:get({}, 'AutoCampZ')) then
        runtime.bardPullHeld = false
        return false
    end
    local tank = tankId()
    if not tank then runtime.bardPullHeld = false; return false end
    -- A single damaged mob already in camp is an established fight.
    -- Do not wait on missing victim data or a stale monk return snapshot.
    if focus and #enemies == 1 and enemies[1].id == focus.id and
        number(TLO.Me.XTarget()) == 1 and M.inCamp(runtime, focus.id) then
        local hp = tonumber(TLO.Spawn('id ' .. focus.id).PctHPs())
        if hp and hp > 0 and hp < 99 then
            for index = 1, math.min(40, math.max(1, number(TLO.Me.XTargetSlots()))) do
                if number(TLO.Me.XTarget(index).ID()) == focus.id then
                    if runtime.bardPullHeld then
                        runtime:log('Bard resuming songs: single damaged mob in camp')
                    end
                    runtime.bardPullHeld = false
                    return false
                end
            end
        end
    end
    local unsecured = false
    for _, enemy in ipairs(enemies) do
        local controlled = runtime.bardControl and runtime.bardControl[enemy.id]
        local mezzed = controlled and mq.gettime() < (controlled.mezExpires or 0)
        if not mezzed and (not M.inCamp(runtime, enemy.id) or
            number(TLO.Spawn('id ' .. enemy.id).TargetOfTarget.ID()) ~= tank) then
            unsecured = true
            break
        end
    end
    local incoming, pullTarget, puller = incomingPull(runtime)
    if #enemies == 0 then
        unsecured = number(TLO.Me.XTarget()) > 0 or incoming
    elseif incoming and (not M.inCamp(runtime, puller) or
        (pullTarget > 0 and not M.inCamp(runtime, pullTarget))) then
        -- An existing camp fight must not hide a second incoming pull.
        unsecured = true
    end
    if unsecured then
        -- Keep an emergency in-camp mez alive across pulses.
        if not runtime.bardCC or runtime.bardCC.kind ~= 'mez' then
            stopActions(runtime)
            runtime.bardCC = nil
        end
        runtime.bardArea = nil
        if not runtime.bardPullHeld then runtime:log('Bard holding songs: incoming pull not secured by tank in camp') end
    elseif runtime.bardPullHeld then runtime:log('Bard resuming songs: tank secured pull in camp') end
    runtime.bardPullHeld = unsecured
    return unsecured
end

-- Fade only on a confirmed NPC victim, never merely for being on a hate list.
function M.escape(runtime, focus, enemies)
    local now = mq.gettime()
    if runtime.bardFadePending then
        stopActions(runtime)
        if TLO.Me.Invis() then
            runtime:log('Bard Fading Memories confirmed: invisible')
            runtime.bardFadePending = nil
            runtime.bardFadeOwned = true
            return true
        end
        if now < runtime.bardFadePending then return true end
        runtime:log('Bard Fading Memories unconfirmed; retry deferred')
        runtime.bardFadePending = nil
    end
    if TLO.Me.Invis() then
        -- Clear only invisibility from our own confirmed escape, once the
        -- handoff is safe. A manual invisibility buff remains untouched.
        if runtime.bardFadeOwned and enemies and not M.hold(runtime, focus, enemies) and
            now >= (runtime.bardVisibleRetry or 0) then
            runtime:command({}, '/makemevisible')
            runtime.bardVisibleRetry = now + 1000
        end
        return true
    end
    runtime.bardFadeOwned = nil
    if TLO.Me.Hovering() or TLO.Me.Zoning() or TLO.Me.Stunned() or
        TLO.Me.State() == 'DEAD' or now < (runtime.bardFadeRetry or 0) then return false end
    local selfId = number(TLO.Me.ID())
    if selfId <= 0 then return false end
    local attacking = false
    for index = 1, math.min(40, math.max(number(TLO.Me.XTarget()), number(TLO.Me.XTargetSlots())) ) do
        local id = number(TLO.Me.XTarget(index).ID())
        if id > 0 and TLO.Spawn('id ' .. id).Type() == 'NPC' and
            number(TLO.Spawn('id ' .. id).TargetOfTarget.ID()) == selfId then attacking = true; break end
    end
    if not attacking or not TLO.Me.AltAbilityReady('Fading Memories')() then return false end
    local cost = tonumber(TLO.Me.AltAbility('Fading Memories').Spell.Mana())
    local mana = tonumber(TLO.Me.CurrentMana())
    if not cost or not mana or mana < cost then return false end
    stopActions(runtime)
    runtime.bardCC = nil
    runtime.bardArea = nil
    runtime.bardFadeRetry = now + 10000
    runtime.bardFadePending = now + 2000
    runtime:command({}, '/alt act 212')
    runtime:log('Bard Fading Memories requested: NPC attacking bard')
    return true
end

return M
