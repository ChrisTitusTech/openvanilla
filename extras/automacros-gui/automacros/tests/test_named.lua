return function(setup,mock,eq)
    local saved=mock.values
    local Named=require('automacros.named')
    local TLO=require('automacros.tlo').TLO
    mock.values={['Plugin[MQ2SpawnMaster].IsLoaded']='TRUE',['SpawnMaster']='TRUE',
        ['SpawnMaster.Search']='10',['Spawn[id 500].ID']='500',
        ['Spawn[id 500].Type']='NPC',['Spawn[id 500].Named']='TRUE',
        ['SpawnMaster.HasSpawn[500]']='FALSE',['Target.ID']='123'}
    local commands=#mock.commands
    eq(Named.isNamed(TLO.Spawn('id 500')),false,'curated list rejects capitalized trash')
    mock.values['Spawn[id 500].Named']='FALSE';mock.values['SpawnMaster.HasSpawn[500]']='TRUE'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'curated mission/raid names override native false')
    mock.values['Spawn[id 500].Named']='TRUE';mock.values['SpawnMaster.HasSpawn[500]']='NULL'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'unavailable plugin query retains native protection')
    mock.values['SpawnMaster.HasSpawn[500]']='FALSE';mock.values['SpawnMaster.Search']='0'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'unconfigured zone retains native detection')
    mock.values['SpawnMaster.Search']='10';mock.values['SpawnMaster']='FALSE'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'disabled monitoring retains native detection')
    mock.values['SpawnMaster']='TRUE';mock.values['Plugin[MQ2SpawnMaster].IsLoaded']='FALSE'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'unloaded plugin retains native detection')
    mock.values['Plugin[MQ2SpawnMaster].IsLoaded']='TRUE'
    eq(Named.isNamed(TLO.Spawn('id 500')),false,'plugin reload takes effect without a cached TLO')
    mock.values['Zone.ID']='815';mock.values['SpawnMaster.Search']='0'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'zoning to an unconfigured list restores native behavior')
    -- A custom datatype's ToString can expose "TRUE" instead of native bool.
    local previous=rawget(TLO,'SpawnMaster')
    local enabled='TRUE'
    TLO.SpawnMaster=setmetatable({Search=function() return 10 end,
        HasSpawn=function() return function() return false end end},
        {__call=function() return enabled end})
    eq(Named.isNamed(TLO.Spawn('id 500')),false,'custom datatype TRUE string enables curated lookup')
    enabled='FALSE'
    eq(Named.isNamed(TLO.Spawn('id 500')),true,'custom datatype FALSE string disables curated lookup')
    rawset(TLO,'SpawnMaster',previous)
    eq(#mock.commands,commands,'classification never retargets or operates the client')
    eq(TLO.Target.ID(),123,'tank remains selected during arbitrary spawn checks')
    mock.values=saved
    print('PASS SpawnMaster curated classification, unavailable/disabled/unconfigured fallbacks and no retargeting')
end
