-- Exercise the actual script through a mocked MQ adapter.
local source='setfilters.lua'
local originalPrint=print
for _,mode in ipairs({'normal','missing-hide','closed','unknown','missing-all','selection-timeout','reordered','transient','rejected'}) do
    local rows={{'Group Chat','Hide'},{'Mercenary Messages','Show'},{'My Misses','Show'},{'Mission Updates','Show'}}
    if mode=='unknown' then rows={{'Unknown Filter','Show'}} end
    local selected=1
    local selections={}
    local mutations=0
    local output={}
    print=function(s) output[#output+1]=s end
    package.loaded.mq={configDir='/tmp',delay=function() end,
        cmd=function() end,
        cmdf=function(_,control,notification,index)
            if mode~='selection-timeout' then selections[control]=index end
            if control=='ONP_ChatSettingsList' then
                selected=index
                if mode=='reordered' then rows[1],rows[2]=rows[2],rows[1] end
            end
            if control=='ONP_FilterComboBox' then
                mutations=mutations+1
                if mode~='rejected' and not (mode=='transient' and mutations==1) then rows[selected][2]=index==1 and 'Show' or 'Hide' end
            end
        end,
        parse=function(e)
            if e:find('.Open',1,true) then return mode=='closed' and 'FALSE' or 'TRUE' end
            assert(not e:find('.ID',1,true),'Unsupported Window.ID queried')
            if e:find('.ScreenID',1,true) then return 'ONP_ChatSettingsList' end
            if e:find('.SelectedIndex',1,true) then
                local control=e:match('Child%[([^]]+)%]')
                return tostring(selections[control] or 0)
            end
            if e:find('=All',1,true) then return mode=='missing-all' and '0' or '12' end
            if e:find('.Items',1,true) then return tostring(#rows) end
            if e:find('=Show',1,true) then return '1' end
            if e:find('=Hide',1,true) then return mode=='missing-hide' and '0' or '2' end
            local i,col=e:match('List%[(%d+),(%d+)%]')
            if i then return rows[tonumber(i)][tonumber(col)==1 and 1 or 2] end
            return 'NULL'
        end}
    dofile(source)
    local log=table.concat(output,'\n')
    if mode=='normal' or mode=='transient' then
        assert(rows[1][2]=='Show' and rows[2][2]=='Hide' and rows[3][2]=='Hide')
        assert(rows[4][2]=='Show','Mission messages must not match misses')
        assert(log:find('0 failures',1,true),log)
    elseif mode=='rejected' then assert(log:find('FAILED:',1,true),log)
    elseif mode=='missing-hide' then assert(log:find('FAILED: Mercenary',1,true),log)
    elseif mode=='reordered' then assert(mutations==0 and log:find('Stopped:',1,true),log)
    elseif mode=='closed' or mode=='missing-all' or mode=='selection-timeout' then assert(log:find('Stopped:',1,true),log)
    elseif mode=='unknown' then assert(log:find('no settings were verified',1,true),log) end
    originalPrint('PASS setfilters '..mode)
end
print=originalPrint
