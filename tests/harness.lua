-- Minimal stand-in for DFHack's script loader so the pure modules can be
-- tested with a stock Lua 5.3 interpreter: `lua5.3 tests/run.lua`.

local ROOT = (arg and arg[0] or ''):match('^(.*)/tests/[^/]+$') or '.'
local SCRIPTS = ROOT .. '/scripts_modactive/'

local loaded = {}

function reqscript(name)
    if loaded[name] then return loaded[name] end
    local env = setmetatable({}, {__index=_G})
    env.dfhack_flags = {module=true}
    loaded[name] = env
    local chunk = assert(loadfile(SCRIPTS .. name .. '.lua', 't', env))
    chunk()
    return env
end

local H = {passed=0, failed=0, root=ROOT}

function H.test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        H.passed = H.passed + 1
        print('ok   ' .. name)
    else
        H.failed = H.failed + 1
        print('FAIL ' .. name .. '\n' .. tostring(err))
    end
end

function H.eq(a, b, msg)
    if a ~= b then
        error(('%s: expected %s, got %s'):format(msg or 'eq', tostring(b), tostring(a)), 2)
    end
end

function H.ok(v, msg)
    if not v then error(msg or 'expected truthy', 2) end
end

return H
