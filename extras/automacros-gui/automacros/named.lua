-- Encounter policy, not MQ's capitalization-based Named heuristic.
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local M={}
-- ToV Kael Drakkel (kaeltwo), not original Kael or RoF kaelshard.
-- https://tov.eqresource.com/namekaeldrakkel.php (checked 2026-12-05)
local kael={
    ['black fang']=true, ['direfang']=true, ['drendar blackblade']=true,
    ['fjokar frozenshard']=true, ['irrek bloodfist']=true,
    ['kallis stormcaller']=true, ['keldor dek`torek']=true,
    ['klraggek the slayer']=true, ['velden dragonbane']=true,
    ['vkjen thunderslayer']=true,
}
local function normalize(name)
    if not name or name=='' or name=='NULL' then return nil end
    name=name:match('^%s*(.-)%s*$'):lower()
    return name:gsub('^#',''):gsub('%d+$',''):gsub('_',' '):gsub("'",'`'):gsub('%s+',' ')
end
function M.isNamed(spawn)
    if tlo.number(TLO.Zone.ID())~=829 then return tlo.yes(spawn.Named()) end
    local kind=tlo.str(spawn.Type())
    if kind~='NULL' and kind~='' and kind~='NPC' then return false end
    local name=normalize(tlo.str(spawn.CleanName())) or normalize(tlo.str(spawn.Name()))
    -- Missing name data must not silently remove existing named protection.
    if not name then return tlo.yes(spawn.Named()) end
    return kael[name]==true
end
return M
