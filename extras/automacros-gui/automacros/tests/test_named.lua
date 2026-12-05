return function(setup,mock,eq)
    local saved=mock.values
    local Named=require('automacros.named')
    local TLO=require('automacros.tlo').TLO
    mock.values={['Zone.ID']='829',['Spawn[id 500].Type']='NPC',['Spawn[id 500].Named']='FALSE'}
    local mob=TLO.Spawn('id 500')
    for _,name in ipairs({'Black Fang','Direfang','Drendar Blackblade','Fjokar Frozenshard',
        'Irrek Bloodfist','Kallis Stormcaller','Keldor Dek`Torek','Klraggek the Slayer',
        'Velden Dragonbane','Vkjen Thunderslayer'}) do
        mock.values['Spawn[id 500].CleanName']=name
        eq(Named.isNamed(mob),true,'Kael rare is recognized independently of native heuristic: '..name)
    end
    mock.values['Spawn[id 500].Named']='TRUE'
    for _,name in ipairs({'Legionnaire Blizzardwalker','Sergeant Voldeyen','Sergeant Boryek',
        'Adjutant Skjell','Sentinel Nellenar','a frost giant lord','a storm giant soldier'}) do
        mock.values['Spawn[id 500].CleanName']=name
        eq(Named.isNamed(mob),false,'capitalized Kael trash does not trigger rare policy: '..name)
    end
    mock.values['Spawn[id 500].CleanName']=" #Keldor_Dek'Torek "
    eq(Named.isNamed(mob),true,'native marker, underscores and apostrophe variants normalize')
    mock.values['Spawn[id 500].Type']='PC'
    eq(Named.isNamed(mob),false,'a player name cannot impersonate a Kael rare')
    mock.values['Spawn[id 500].Type']='NPC';mock.values['Spawn[id 500].CleanName']='NULL'
    mock.values['Spawn[id 500].Name']='Black_Fang00'
    eq(Named.isNamed(mob),true,'native Name is a fallback when CleanName is unavailable')
    mock.values['Spawn[id 500].Name']='NULL'
    eq(Named.isNamed(mob),true,'missing name data retains native protection')
    mock.values['Spawn[id 500].CleanName']='Sergeant Voldeyen'
    for _,zone in ipairs({113,448,815,0}) do
        mock.values['Zone.ID']=tostring(zone)
        eq(Named.isNamed(mob),true,'other zones retain native named classification: '..zone)
        mock.values['Spawn[id 500].Named']='FALSE'
        eq(Named.isNamed(mob),false,'other zones retain native ordinary classification: '..zone)
        mock.values['Spawn[id 500].Named']='TRUE'
    end
    mock.values['Zone.ID']='829'
    eq(Named.isNamed(mob),false,'returning to Kael immediately uses its own list')
    mock.values=saved
    print('PASS Kael rare list, capitalized trash exclusions, native fallback, normalization and zone isolation')
end
