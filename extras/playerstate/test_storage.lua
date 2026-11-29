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
local contender, lock_error = storage.try_lock(path)
assert(contender == nil and lock_error == nil) -- normal election contention
-- Replacement of an open, unshared destination must fail without removing it.
local ok, err = storage.write(path .. '.lock', 'replacement')
assert(not ok and err:find('replacement failed'))
storage.unlock(lock)
lock = nil
assert(read(path .. '.lock') == 'protected\n')
lock = storage.lock(path)
lock = nil
collectgarbage('collect')
-- Forced script teardown can rely on the finalizer, not only explicit unlock.
lock = assert(storage.try_lock(path))
storage.unlock(lock)
local invalid, invalid_error = storage.try_lock(path .. '/missing/state')
assert(invalid == nil and invalid_error:find('cannot acquire collector lock'))
os.remove(path)
os.remove(path .. '.lock')
assert(not io.open(path .. '.lock.tmp', 'rb'))
print('Windows atomic replacement, lock exclusion/release and write failure checks passed')
