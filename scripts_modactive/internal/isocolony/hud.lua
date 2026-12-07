--@ module = true
-- Layout of the text HUD (top bar, bottom toolbar, tool row, inspector).
-- Pure Lua so drawing and mouse hit-testing share one source of truth.

local input = reqscript('internal/isocolony/input')

CAT_ACTIONS = {
    dig='cat_dig', workshop='cat_workshop', furniture='cat_furniture',
    construct='cat_construct', stockpile='cat_stockpile', zone='cat_zone',
    remove='cat_remove',
}

PANEL_W = 34

-- returns {cats = {button...}, tools = {button...}, tool_rows, panel = rect|nil}
-- button = {x1, x2, y, label, index, active}
function layout(cols, rows, categories, bindings, state)
    local L = {cats={}, tools={}}
    local x = 1
    local y = rows - 1
    for i, cat in ipairs(categories) do
        local key = input.label(bindings, CAT_ACTIONS[cat.id] or '')
        local text = (' %s %s '):format(key, cat.label)
        L.cats[#L.cats + 1] = {x1=x, x2=x + #text - 1, y=y, label=text, index=i,
                               active=state.cat == i}
        x = x + #text + 1
    end
    local cat = state.cat and categories[state.cat]
    L.tool_rows = 0
    if cat then
        local lines = {{}}
        x = 1
        for i, tool in ipairs(cat.tools) do
            local text = ' ' .. tool.label .. ' '
            if x + #text >= cols - 1 then
                lines[#lines + 1] = {}
                x = 1
            end
            local line = lines[#lines]
            line[#line + 1] = {x1=x, x2=x + #text - 1, label=text, index=i, active=state.tool == i}
            x = x + #text + 1
        end
        L.tool_rows = #lines
        for li, line in ipairs(lines) do
            for _, b in ipairs(line) do
                b.y = rows - 2 - (#lines - li)
                L.tools[#L.tools + 1] = b
            end
        end
    end
    if state.inspect then
        L.panel = {x1=cols - PANEL_W - 1, y1=2, x2=cols - 2, y2=2 + #state.inspect + 3}
    end
    return L
end

function hit(L, cx, cy)
    for _, b in ipairs(L.cats) do
        if cy == b.y and cx >= b.x1 and cx <= b.x2 then return 'cat', b.index end
    end
    for _, b in ipairs(L.tools) do
        if cy == b.y and cx >= b.x1 and cx <= b.x2 then return 'tool', b.index end
    end
    if L.panel and cx >= L.panel.x1 and cx <= L.panel.x2 and cy >= L.panel.y1 and cy <= L.panel.y2 then
        return 'panel'
    end
    if cy == 0 then return 'topbar' end
end

HELP_ACTIONS = {
    {'pan_up', 'Pan (also arrows, middle-drag)', {'pan_up', 'pan_left', 'pan_down', 'pan_right'}},
    {'rotate_ccw', 'Rotate camera', {'rotate_ccw', 'rotate_cw'}},
    {'zoom_in', 'Zoom', {'zoom_in', 'zoom_out'}},
    {'layer_up', 'Layer up / down', {'layer_up', 'layer_down'}},
    {'pause', 'Pause', {'pause'}},
    {'speed_1', 'Game speed', {'speed_1', 'speed_2', 'speed_3'}},
    {'tool_next', 'Next / previous tool', {'tool_next', 'tool_prev'}},
    {'priority_up', 'Dig priority', {'priority_down', 'priority_up'}},
    {'toggle_walls', 'Cut-away / full walls', {'toggle_walls'}},
    {'depth_more', 'Levels shown below', {'depth_less', 'depth_more'}},
    {'toggle_zones', 'Show / hide zones', {'toggle_zones'}},
    {'open_classic', 'Open selection in classic UI', {'open_classic'}},
    {'cancel', 'Cancel tool / close', {'cancel'}},
    {'close', 'Toggle isometric UI', {'close'}},
    {'help', 'This help', {'help'}},
}

function help_lines(bindings)
    local lines = {'Left-click/drag: use tool or inspect.  Right-click: cancel tool.'}
    for _, h in ipairs(HELP_ACTIONS) do
        local keys = {}
        for _, a in ipairs(h[3]) do keys[#keys + 1] = input.label(bindings, a) end
        lines[#lines + 1] = ('%-22s %s'):format(table.concat(keys, '/'), h[2])
    end
    return lines
end
