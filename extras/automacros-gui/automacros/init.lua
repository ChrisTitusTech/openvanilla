-- /lua run automacros
-- /lua run automacros probe  (read-only diagnostics)
local mq = require('mq')
local R = require('automacros.runtime')
local class = (mq.TLO.Me.Class.ShortName() or ''):lower()
local name = mq.TLO.Me.CleanName() or 'unknown'
local supported = {brd=true,clr=true,war=true,mnk=true}
local mode, campArg = ...
if not supported[class] then
    print('[AutoLua] Unsupported class: '..class..'; supported: BRD, CLR, WAR, MNK')
    return
end
if mode == 'probe' then
    print('[AutoLua] Probe: '..name..' class='..class)
    print('[AutoLua] Config directory: '..mq.configDir)
    print('[AutoLua] Lua and TLO access OK; gems='..tostring(mq.TLO.Me.NumGems()))
    if mq.TLO.Plugin('MQ2DanNet').IsLoaded() then
        print('[AutoLua] DanNet peers='..tostring(mq.TLO.DanNet.PeerCount()))
        local r=R.new(require('automacros.shared'),require('automacros.'..class),name)
        local peer=mq.TLO.DanNet.Name()
        r:query(peer,'Me.CleanName','5')
        local result=r.queryResults[peer:lower()..'\0Me.CleanName']
        print('[AutoLua] DanNet self read: '..(result and result.value or 'unavailable'))
    end
    return
end
local macro = mq.TLO.Macro.Name()
if macro and macro ~= '' and macro ~= 'NULL' then
    print('[AutoLua] Stop active macro '..macro..' with /endmacro first.')
    return
end
local shared=require('automacros.shared')
local logic=require('automacros.'..class)
local r=R.new(shared,logic,name)
if mode=='reload' then r.reloadCamp=require('automacros.camp').decodeReload(campArg) or {} end
r:register()
local guiOK,gui=pcall(function() return require('automacros.gui').attach(r,class) end)
if guiOK then
    r.gui=gui
else
    r:log('GUI unavailable: '..tostring(gui))
    print('[AutoLua] GUI unavailable; commands remain available.')
end
r:log('Starting AutoLua 1.5 class='..class)
print('[AutoLua] Starting '..class:upper()..'; /autolua gui | /autolua help | /autolua stop')
-- LuaJIT supports yielding from pcall/xpcall; any unexpected error is logged.
local ok,err=xpcall(function() r:call('main') end,debug.traceback)
if not ok then
    if r.funcs.onstop then pcall(function() r:call('onstop') end) end
    r:log('ERROR '..tostring(err))
    print('[AutoLua] ERROR '..tostring(err))
elseif r.running then
    r:log('Main returned')
end
