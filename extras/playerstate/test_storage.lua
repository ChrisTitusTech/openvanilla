-- Run with the Windows LuaJIT executable under Proton from the repository root.
package.path = './extras/?.lua;' .. package.path
local storage = require('playerstate.storage')
local path = os.tmpname()
local function read(name)
    local file = assert(io.open(name, 'rb'))
    local text = file:read('*a')
    file:close()
    return text
end
assert(storage.write(path, 'first'))
assert(storage.write(path, 'second'))
assert(read(path) == 'second\n')
assert(storage.write(path .. '.lock', 'protected'))
local lock = storage.lock(path)
assert(not pcall(storage.lock, path))
-- Replacement of an open, unshared destination must fail without removing it.
local ok, err = storage.write(path .. '.lock', 'replacement')
assert(not ok and err:find('replacement failed'))
lock = nil
collectgarbage('collect')
assert(read(path .. '.lock') == 'protected\n')
lock = storage.lock(path)
lock = nil
collectgarbage('collect')
os.remove(path)
os.remove(path .. '.lock')
assert(not io.open(path .. '.lock.tmp', 'rb'))
print('Windows atomic replacement, lock exclusion/release and write failure checks passed')
