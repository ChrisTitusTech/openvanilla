-- MQ runs under Windows/Proton. Use Win32 replacement and locking semantics:
-- os.rename cannot replace an existing destination on Windows.
local ffi = require('ffi')
ffi.cdef[[
    int MultiByteToWideChar(unsigned int, unsigned long, const char*, int, uint16_t*, int);
    void* CreateFileW(const uint16_t*, unsigned long, unsigned long, void*, unsigned long, unsigned long, void*);
    int MoveFileExW(const uint16_t*, const uint16_t*, unsigned long);
    int CloseHandle(void*);
    unsigned long GetLastError(void);
]]
local win = ffi.load('kernel32')
local function wide(path)
    local size = win.MultiByteToWideChar(65001, 8, path, -1, nil, 0)
    assert(size > 0, 'invalid UTF-8 path')
    local result = ffi.new('uint16_t[?]', size)
    assert(win.MultiByteToWideChar(65001, 8, path, -1, result, size) > 0)
    return result
end
local M = {}
function M.lock(path)
    -- OPEN_ALWAYS, no sharing. The OS releases this lock even after /lua stop.
    local handle = win.CreateFileW(wide(path .. '.lock'), 0x40000000, 0, nil, 4, 0x80, nil)
    assert(handle ~= ffi.cast('void*', -1),
        'cannot acquire collector lock (another collector may be running), Win32 error ' .. win.GetLastError())
    return ffi.gc(handle, win.CloseHandle)
end
function M.write(path, content)
    local temp = path .. '.tmp'
    local file, err = io.open(temp, 'wb')
    if not file then return nil, err end
    local written, write_err = file:write(content .. '\n')
    local closed, close_err = file:close()
    if not written or not closed then
        os.remove(temp)
        return nil, write_err or close_err
    end
    -- REPLACE_EXISTING | WRITE_THROUGH, on the same filesystem.
    if win.MoveFileExW(wide(temp), wide(path), 9) == 0 then
        local code = win.GetLastError()
        os.remove(temp)
        return nil, 'snapshot replacement failed, Win32 error ' .. code
    end
    return true
end
return M
