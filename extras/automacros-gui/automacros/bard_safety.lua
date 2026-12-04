-- Emergency escape independent of camp positioning.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO, number = tlo.TLO, tlo.number
local M = {}

local function stopActions(runtime)
    if TLO.Me.Combat() then runtime:command({}, '/squelch /attack off') end
    if TLO.Stick.Active() or TLO.Stick.Status() == 'ON' then runtime:command({}, '/stick off') end
    if number(TLO.Me.Casting.ID()) > 0 then runtime:command({}, '/stopcast') end
    runtime:set({}, 'castready', 0)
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
        local stillAttacked = false
        local selfId = number(TLO.Me.ID())
        for _, enemy in ipairs(enemies or {}) do
            if selfId > 0 and number(TLO.Spawn('id ' .. enemy.id).TargetOfTarget.ID()) == selfId then
                stillAttacked = true
                break
            end
        end
        -- Clear only invisibility from our own confirmed escape, once the
        -- bard is no longer attacked. Manual invisibility remains untouched.
        if runtime.bardFadeOwned and enemies and not stillAttacked and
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
