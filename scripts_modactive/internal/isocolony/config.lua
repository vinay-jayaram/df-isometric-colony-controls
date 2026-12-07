--@ module = true
-- Default settings and keybindings. Players can override any of these in
-- dfhack-config/isocolony.json (see README).
--
-- Key specs:
--   'NAME'        a DF/DFHack interface key (e.g. CUSTOM_W, CONTEXT_SCROLL_UP)
--   'SHIFT+NAME'  same, but only while Shift is held (also CTRL+, ALT+)
--   'CHAR:x'      a typed character

DEFAULTS = {
    pan_speed = 1,          -- tiles per keypress
    pan_speed_fast = 6,
    depth = 40,             -- max z-levels scanned below the current layer
    wall_mode = 'low',      -- 'low' (cut-away walls) or 'full'
    speeds = {1, 2, 4},     -- multipliers of the FPS cap at open time
    dig_priority = 4,
    texture_budget = 600,   -- new cell textures composed per frame
    bindings = {
        pan_up          = {'CUSTOM_W', 'KEYBOARD_CURSOR_UP', 'CURSOR_UP'},
        pan_down        = {'CUSTOM_S', 'KEYBOARD_CURSOR_DOWN', 'CURSOR_DOWN'},
        pan_left        = {'CUSTOM_A', 'KEYBOARD_CURSOR_LEFT', 'CURSOR_LEFT'},
        pan_right       = {'CUSTOM_D', 'KEYBOARD_CURSOR_RIGHT', 'CURSOR_RIGHT'},
        pan_up_fast     = {'CUSTOM_SHIFT_W', 'KEYBOARD_CURSOR_UP_FAST', 'CURSOR_UP_FAST'},
        pan_down_fast   = {'CUSTOM_SHIFT_S', 'KEYBOARD_CURSOR_DOWN_FAST', 'CURSOR_DOWN_FAST'},
        pan_left_fast   = {'CUSTOM_SHIFT_A', 'KEYBOARD_CURSOR_LEFT_FAST', 'CURSOR_LEFT_FAST'},
        pan_right_fast  = {'CUSTOM_SHIFT_D', 'KEYBOARD_CURSOR_RIGHT_FAST', 'CURSOR_RIGHT_FAST'},
        rotate_ccw      = {'CUSTOM_Q'},
        rotate_cw       = {'CUSTOM_E'},
        layer_up        = {'SHIFT+CONTEXT_SCROLL_UP', 'CUSTOM_R', 'CURSOR_UP_Z',
                           'KEYBOARD_CURSOR_UP_Z', 'STANDARDSCROLL_PAGEUP'},
        layer_down      = {'SHIFT+CONTEXT_SCROLL_DOWN', 'CUSTOM_F', 'CURSOR_DOWN_Z',
                           'KEYBOARD_CURSOR_DOWN_Z', 'STANDARDSCROLL_PAGEDOWN'},
        zoom_in         = {'CONTEXT_SCROLL_UP', 'CHAR:=', 'CHAR:+'},
        zoom_out        = {'CONTEXT_SCROLL_DOWN', 'CHAR:-'},
        pause           = {'D_PAUSE', 'CHAR: '},
        speed_1         = {'CHAR:1'},
        speed_2         = {'CHAR:2'},
        speed_3         = {'CHAR:3'},
        cat_dig         = {'CUSTOM_T'},
        cat_workshop    = {'CUSTOM_B'},
        cat_furniture   = {'CUSTOM_N'},
        cat_construct   = {'CUSTOM_C'},
        cat_stockpile   = {'CUSTOM_G'},
        cat_zone        = {'CUSTOM_Z'},
        cat_remove      = {'CUSTOM_X'},
        tool_next       = {'CHANGETAB'},
        tool_prev       = {'SEC_CHANGETAB'},
        priority_up     = {'CHAR:]'},
        priority_down   = {'CHAR:['},
        toggle_walls    = {'CUSTOM_V'},
        toggle_zones    = {'CUSTOM_SHIFT_Z'},
        depth_more      = {'CHAR:.'},
        depth_less      = {'CHAR:,'},
        open_classic    = {'SELECT'},
        help            = {'CHAR:?', 'CUSTOM_H'},
        cancel          = {'LEAVESCREEN'},
        close           = {'CUSTOM_CTRL_I'},
    },
}

local function merge(base, over)
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for k, v in pairs(over or {}) do
        if type(v) == 'table' and type(base[k]) == 'table' and #v == 0 then
            out[k] = merge(base[k], v)
        else
            out[k] = v
        end
    end
    return out
end

function load(path)
    local user = {}
    if dfhack and dfhack.filesystem and dfhack.filesystem.isfile(path) then
        local ok, data = pcall(function() return require('json').decode_file(path) end)
        if ok and type(data) == 'table' then
            user = data
        else
            dfhack.printerr('isocolony: could not parse ' .. path)
        end
    end
    return merge(DEFAULTS, user)
end

function merged(over)
    return merge(DEFAULTS, over)
end
