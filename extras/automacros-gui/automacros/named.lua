-- SpawnMaster owns curated encounter names; native Named is the fallback.
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local M={}
local function patterns()
    if tlo.yes(TLO.Plugin('MQ2SpawnMaster').IsLoaded()) and
        tlo.on(TLO.SpawnMaster()) then return tlo.number(TLO.SpawnMaster.Search()) end
    return 0
end
function M.source()
    local count=patterns()
    return count>0 and ('MQ2SpawnMaster ('..count..' watch patterns)') or 'Native fallback (SpawnMaster unavailable or no zone list)'
end
function M.isNamed(spawn)
    if patterns()>0 then
        local id=tlo.number(spawn.ID())
        if id>0 and tlo.str(spawn.Type())=='NPC' then
            local watched=TLO.SpawnMaster.HasSpawn(id)()
            if watched~=nil then return tlo.yes(watched) end
        end
    end
    -- Unloaded/disabled plugin, unconfigured zone or unavailable API data.
    return tlo.yes(spawn.Named())
end
return M
