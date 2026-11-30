local M={}
-- Pair repeated public deliveries only across different receiving characters within 15 seconds.
function M.merge(characters)
    local incoming={}
    for _,state in pairs(characters) do
        for _,m in ipairs(state.chat or {}) do
            if type(m)=='table' and type(m.text)=='string' and type(m.at)=='number' then
                incoming[#incoming+1]={text=m.text,at=m.at,channel=m.channel,
                    recipient=state.character,server=state.server,zone=m.zone}
            end
        end
    end
    table.sort(incoming,function(a,b) return a.at<b.at end)
    local result={}
    for _,m in ipairs(incoming) do
        local duplicate=false
        if m.channel~='Tell' then
            for i=#result,1,-1 do
                local old=result[i]
                if m.at-old.at>15 then break end
                if old.channel==m.channel and old.text==m.text and old.server==m.server and old.zone==m.zone and not old.seen[m.recipient] then
                    old.seen[m.recipient]=true;duplicate=true;break
                end
            end
        end
        if not duplicate then m.seen={[m.recipient]=true};result[#result+1]=m end
    end
    while #result>200 do table.remove(result,1) end
    for _,m in ipairs(result) do m.seen=nil end
    return result
end
return M
