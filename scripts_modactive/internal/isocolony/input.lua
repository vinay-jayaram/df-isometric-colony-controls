--@ module = true
-- Maps a DFHack keys table + modifier state to an action name using the
-- bindings from config.lua. Pure Lua; no DF access.

local function parse(spec)
    local mods = {}
    while true do
        local m, rest = spec:match('^(%u+)%+(.+)$')
        if not m or (m ~= 'SHIFT' and m ~= 'CTRL' and m ~= 'ALT') then break end
        mods[m:lower()] = true
        spec = rest
    end
    local ch = spec:match('^CHAR:(.)$')
    return {key=not ch and spec or nil, char=ch and string.byte(ch) or nil, mods=mods}
end

-- compile bindings into a list of {action, spec}, most specific first
function compile(bindings)
    local list = {}
    for action, specs in pairs(bindings) do
        for i, s in ipairs(specs) do
            local p = parse(s)
            local nmods = 0
            for _ in pairs(p.mods) do nmods = nmods + 1 end
            list[#list + 1] = {action=action, spec=p, nmods=nmods, order=i, raw=s}
        end
    end
    table.sort(list, function(a, b)
        if a.nmods ~= b.nmods then return a.nmods > b.nmods end
        if a.action ~= b.action then return a.action < b.action end
        return a.order < b.order
    end)
    return list
end

local function matches(entry, keys, mods)
    local s = entry.spec
    for m in pairs(s.mods) do
        if not mods[m] then return false end
    end
    if s.char then return keys._STRING == s.char end
    return keys[s.key] and true or false
end

-- returns the matched action name or nil
function resolve(compiled, keys, mods)
    mods = mods or {}
    for _, entry in ipairs(compiled) do
        if matches(entry, keys, mods) then return entry.action end
    end
end

-- human-readable label for the first binding of an action
function label(bindings, action)
    local s = (bindings[action] or {})[1]
    if not s then return '' end
    s = s:gsub('CUSTOM_SHIFT_', 'Shift-'):gsub('CUSTOM_CTRL_', 'Ctrl-'):gsub('CUSTOM_', '')
    s = s:gsub('^CHAR: $', 'Space'):gsub('^CHAR:', '')
    s = s:gsub('CONTEXT_SCROLL_UP', 'Wheel up'):gsub('CONTEXT_SCROLL_DOWN', 'Wheel down')
    s = s:gsub('SHIFT%+', 'Shift-'):gsub('LEAVESCREEN', 'Esc'):gsub('SELECT', 'Enter')
    s = s:gsub('SEC_CHANGETAB', 'Shift-Tab'):gsub('CHANGETAB', 'Tab'):gsub('D_PAUSE', 'Space')
    return s
end
