--@ module = true
-- The full-screen isometric fortress UI.

local gui = require('gui')

local compositor = reqscript('internal/isocolony/compositor')
local config = reqscript('internal/isocolony/config')
local hud = reqscript('internal/isocolony/hud')
local input = reqscript('internal/isocolony/input')
local proj = reqscript('internal/isocolony/projection')
local scene_mod = reqscript('internal/isocolony/scene')
local sprites = reqscript('internal/isocolony/sprites')
local tools = reqscript('internal/isocolony/tools')
local world = reqscript('internal/isocolony/world')

CELL_W, CELL_H = 8, 12
CONFIG_PATH = 'dfhack-config/isocolony.json'
REBUILD_MS = 150

local MONTHS = {'Granite', 'Slate', 'Felsite', 'Hematite', 'Malachite', 'Galena',
                'Limestone', 'Sandstone', 'Timber', 'Moonstone', 'Opal', 'Obsidian'}

local backend = {
    create=function(px, w, h) return dfhack.textures.createTile(px, w, h) end,
    texpos=function(h) return dfhack.textures.getTexposByHandle(h) end,
    delete=function(hs) dfhack.textures.deleteHandle(hs) end,
}

local BASE_PEN = dfhack.pen.parse{ch=32, fg=COLOR_BLACK, bg=COLOR_BLACK}
local BAR_PEN = dfhack.pen.parse{ch=32, fg=COLOR_WHITE, bg=COLOR_BLACK}

IsoScreen = defclass(IsoScreen, gui.ZScreen)
IsoScreen.ATTRS{
    focus_path='isocolony',
    defocusable=false,
    initial_pause=false,
    force_pause=false,
    pass_pause=false,
    pass_movement_keys=false,
    pass_mouse_clicks=false,
}

function IsoScreen:init()
    self.cfg = config.load(CONFIG_PATH)
    self.keymap = input.compile(self.cfg.bindings)
    local vp = df.global.gps.main_viewport
    local cx = df.global.window_x + (vp and vp.dim_x or 40) // 2
    local cy = df.global.window_y + (vp and vp.dim_y or 25) // 2
    self.cam = proj.new_camera(cx, cy, df.global.window_z)
    self.scene = scene_mod.new()
    self.comp = compositor.new(backend, CELL_W, CELL_H, {budget=self.cfg.texture_budget})
    local bg = sprites.PALETTE.sky
    local bgpx = {}
    for i = 1, CELL_W * CELL_H do bgpx[i] = sprites.rgba(bg[1], bg[2], bg[3], 255) end
    self.bg_handle = backend.create(bgpx, CELL_W, CELL_H)
    self.st = {
        cat=nil, tool=nil, drag=nil, hover=nil, inspect=nil, selected=nil,
        msg=nil, msg_until=0, help=false, priority=self.cfg.dig_priority,
        depth=self.cfg.depth, wall_mode=self.cfg.wall_mode, show_zones=true,
    }
    self.base_fps = df.global.enabler.fps
    self.speed = 1
    self.dirty = true
    self.last_build = 0
end

function IsoScreen:onDismiss()
    self:set_speed(1)
    self.comp:evict()
    if self.bg_handle then backend.delete({self.bg_handle}) end
    sprites.clear_cache()
    -- leave the classic view looking at the same spot
    dfhack.gui.revealInDwarfmodeMap(
        xyz2pos(math.floor(self.cam.x), math.floor(self.cam.y), self.cam.z), true)
end

function IsoScreen:renderParent() end

function IsoScreen:isMouseOver() return true end

function IsoScreen:flash(msg)
    self.st.msg = msg
    self.st.msg_until = dfhack.getTickCount() + 4000
end

function IsoScreen:set_speed(n)
    local mult = self.cfg.speeds[n] or 1
    local en = df.global.enabler
    en.fps = math.max(1, math.floor(self.base_fps * mult))
    en.fps_per_gfps = en.fps / en.gfps
    self.speed = n
end

function IsoScreen:current_tool()
    local cat = self.st.cat and tools.CATEGORIES[self.st.cat]
    return cat and self.st.tool and cat.tools[self.st.tool]
end

-- mouse position in texture pixels
function IsoScreen:mouse_px()
    local mx, my = dfhack.screen.getMousePixels()
    local gps = df.global.gps
    if mx and gps.tile_pixel_x > 0 and gps.tile_pixel_y > 0 then
        return mx * CELL_W // gps.tile_pixel_x, my * CELL_H // gps.tile_pixel_y
    end
    local cx, cy = dfhack.screen.getMousePos()
    if not cx then return nil end
    return cx * CELL_W + CELL_W // 2, cy * CELL_H + CELL_H // 2
end

function IsoScreen:update_hover()
    local px, py = self:mouse_px()
    local cx, cy = dfhack.screen.getMousePos()
    if not px or (cx and hud.hit(self.layout or {cats={}, tools={}}, cx, cy)) then
        self.st.hover = nil
        return
    end
    local h = self.scene:pick(px, py)
    local old = self.st.hover
    if h and (not old or old.x ~= h.x or old.y ~= h.y or old.z ~= h.z) then
        self.st.hover = h
        self.dirty = true
    end
end

function IsoScreen:preview_rect()
    local tool = self:current_tool()
    if not tool then return nil end
    local b = self.st.drag and self.st.drag.b or self.st.hover
    if not b then return nil end
    local r = tools.tool_rect(tool, self.st.drag and self.st.drag.a, b)
    return r
end

function IsoScreen:update_drag()
    local drag = self.st.drag
    if not drag then return end
    if self.st.hover then
        local h = self.st.hover
        drag.b = {x=h.x, y=h.y, z=drag.a.z}
    end
    if df.global.enabler.mouse_lbut == 0 then
        self.st.drag = nil
        self:apply_tool(tools.tool_rect(self:current_tool(), drag.a, drag.b))
    end
end

function IsoScreen:apply_tool(rect)
    local tool = self:current_tool()
    if not tool or not rect then return end
    local ok, res = pcall(tools.apply, tool, rect, {
        quickfort=reqscript('quickfort'), world=world, priority=self.st.priority,
    })
    self:flash(ok and (tool.label .. ': ' .. res) or ('Error: ' .. tostring(res)))
    self.dirty = true
end

function IsoScreen:update_frame()
    local cols, rows = dfhack.screen.getWindowSize()
    local sw, sh = cols * CELL_W, rows * CELL_H
    local now = dfhack.getTickCount()
    self:update_drag()
    if self.dirty or now - self.last_build >= REBUILD_MS or (self.frame and not self.frame.complete) then
        local xmax, ymax, zmax = dfhack.maps.getTileSize()
        proj.clamp(self.cam, xmax, ymax, zmax)
        local rcam = {x=math.floor(self.cam.x) + 0.5, y=math.floor(self.cam.y) + 0.5,
                      z=self.cam.z, rot=self.cam.rot, zoom=self.cam.zoom}
        local p = self:preview_rect()
        if p then p.valid = true end
        local items = self.scene:build(rcam, sw, sh, world, {
            depth=self.st.depth, wall_mode=self.st.wall_mode, show_zones=self.st.show_zones,
            hover=not p and self.st.hover or nil, preview=p,
        })
        self.frame = self.comp:build(items, cols, rows, self.frame)
        self.last_build = now
        self.dirty = false
    end
    self:update_hover()
end

local function speed_text(self)
    if df.global.pause_state then return 'PAUSED' end
    return ('Speed %d'):format(self.speed)
end

local function date_text()
    local month = dfhack.world.ReadCurrentMonth() + 1
    local day = dfhack.world.ReadCurrentDay()
    return ('%d %s, %d'):format(day, MONTHS[month] or '?', dfhack.world.ReadCurrentYear())
end

function IsoScreen:draw_world(cols, rows)
    local bgtp = backend.texpos(self.bg_handle)
    local tex = self.frame and self.frame.tex or {}
    local paint = dfhack.screen.paintTile
    for r = 0, rows - 1 do
        local base = r * cols
        for c = 0, cols - 1 do
            paint(BASE_PEN, c, r, 32, tex[base + c + 1] or bgtp)
        end
    end
end

function IsoScreen:onRenderBody(dc)
    self:update_frame()
    local cols, rows = dfhack.screen.getWindowSize()
    self:draw_world(cols, rows)
    local st = self.st
    local L = hud.layout(cols, rows, tools.CATEGORIES, self.cfg.bindings, st)
    self.layout = L
    local sp = dfhack.screen.paintString

    dfhack.screen.fillRect(BAR_PEN, 0, 0, cols - 1, 0)
    local top = (' Isometric Colony | Layer %d | %s | %s | Prio %d | %s help '):format(
        self.cam.z, date_text(), speed_text(self), st.priority, input.label(self.cfg.bindings, 'help'))
    sp({fg=COLOR_WHITE, bg=COLOR_BLACK}, 0, 0, top:sub(1, cols))

    dfhack.screen.fillRect(BAR_PEN, 0, rows - 1, cols - 1, rows - 1)
    for _, b in ipairs(L.cats) do
        sp({fg=b.active and COLOR_BLACK or COLOR_WHITE, bg=b.active and COLOR_YELLOW or COLOR_DARKGREY},
           b.x1, b.y, b.label)
    end
    if L.tool_rows > 0 then
        dfhack.screen.fillRect(BAR_PEN, 0, rows - 1 - L.tool_rows, cols - 1, rows - 2)
        for _, b in ipairs(L.tools) do
            sp({fg=b.active and COLOR_BLACK or COLOR_GREY, bg=b.active and COLOR_LIGHTCYAN or COLOR_BLACK},
               b.x1, b.y, b.label)
        end
    end
    if st.msg and dfhack.getTickCount() < st.msg_until then
        local y = rows - 2 - L.tool_rows
        sp({fg=COLOR_YELLOW, bg=COLOR_BLACK}, 1, y, (' ' .. st.msg .. ' '):sub(1, cols - 2))
    end
    if L.panel then
        local p = L.panel
        dfhack.screen.fillRect(BAR_PEN, p.x1, p.y1, p.x2, p.y2)
        sp({fg=COLOR_YELLOW, bg=COLOR_BLACK}, p.x1 + 1, p.y1, 'Inspector')
        for i, line in ipairs(st.inspect) do
            sp({fg=COLOR_WHITE, bg=COLOR_BLACK}, p.x1 + 1, p.y1 + i + 1, line:sub(1, hud.PANEL_W - 2))
        end
        sp({fg=COLOR_DARKGREY, bg=COLOR_BLACK}, p.x1 + 1, p.y2,
           (input.label(self.cfg.bindings, 'open_classic') .. ': open in classic UI'):sub(1, hud.PANEL_W - 2))
    end
    if st.help then
        local lines = hud.help_lines(self.cfg.bindings)
        local w = 0
        for _, l in ipairs(lines) do w = math.max(w, #l) end
        local x1 = math.max(0, (cols - w) // 2 - 2)
        local y1 = math.max(1, (rows - #lines) // 2 - 1)
        dfhack.screen.fillRect(BAR_PEN, x1, y1, x1 + w + 3, y1 + #lines + 1)
        for i, l in ipairs(lines) do
            sp({fg=COLOR_WHITE, bg=COLOR_BLACK}, x1 + 2, y1 + i, l)
        end
    end
end

function IsoScreen:select_category(i)
    if self.st.cat == i then
        self.st.cat, self.st.tool = nil, nil
    else
        self.st.cat, self.st.tool = i, 1
    end
    self.st.drag = nil
    self.dirty = true
end

function IsoScreen:cycle_tool(delta)
    local cat = self.st.cat and tools.CATEGORIES[self.st.cat]
    if not cat then return end
    self.st.tool = ((self.st.tool or 1) - 1 + delta) % #cat.tools + 1
    self.dirty = true
end

function IsoScreen:inspect_at(px, py)
    local ref = self.scene:pick_ref(px, py)
    local pos = self.scene:pick(px, py)
    self.st.selected = {ref=ref, pos=pos}
    self.st.inspect = world.describe(ref, pos)
    if #self.st.inspect == 0 then self.st.inspect = nil end
end

function IsoScreen:open_classic()
    local sel = self.st.selected
    if not sel then return end
    local pos = sel.pos
    if sel.ref and sel.ref.unit then pos = xyz2pos(dfhack.units.getPosition(sel.ref.unit)) end
    if not pos then return end
    self:dismiss()
    dfhack.gui.revealInDwarfmodeMap(xyz2pos(pos.x, pos.y, pos.z), true, true)
end

local ACTIONS = {}
local function pan(dx, dy, fast)
    return function(self)
        local n = fast and self.cfg.pan_speed_fast or self.cfg.pan_speed
        proj.pan(self.cam, dx * n, dy * n)
    end
end
ACTIONS.pan_up, ACTIONS.pan_down = pan(0, -1), pan(0, 1)
ACTIONS.pan_left, ACTIONS.pan_right = pan(-1, 0), pan(1, 0)
ACTIONS.pan_up_fast, ACTIONS.pan_down_fast = pan(0, -1, true), pan(0, 1, true)
ACTIONS.pan_left_fast, ACTIONS.pan_right_fast = pan(-1, 0, true), pan(1, 0, true)
function ACTIONS.rotate_ccw(self) self.cam.rot = (self.cam.rot + 3) % 4 end
function ACTIONS.rotate_cw(self) self.cam.rot = (self.cam.rot + 1) % 4 end
function ACTIONS.zoom_in(self) proj.set_zoom(self.cam, self.cam.zoom + 1) end
function ACTIONS.zoom_out(self) proj.set_zoom(self.cam, self.cam.zoom - 1) end
function ACTIONS.layer_up(self) self.cam.z = self.cam.z + 1 end
function ACTIONS.layer_down(self) self.cam.z = self.cam.z - 1 end
function ACTIONS.pause(self) df.global.pause_state = not df.global.pause_state end
for i = 1, 3 do
    ACTIONS['speed_' .. i] = function(self)
        self:set_speed(i)
        df.global.pause_state = false
    end
end
for i, cat in ipairs(tools.CATEGORIES) do
    ACTIONS['cat_' .. cat.id] = function(self) self:select_category(i) end
end
function ACTIONS.tool_next(self) self:cycle_tool(1) end
function ACTIONS.tool_prev(self) self:cycle_tool(-1) end
function ACTIONS.priority_up(self) self.st.priority = math.min(7, self.st.priority + 1) end
function ACTIONS.priority_down(self) self.st.priority = math.max(1, self.st.priority - 1) end
function ACTIONS.toggle_walls(self)
    self.st.wall_mode = self.st.wall_mode == 'low' and 'full' or 'low'
end
function ACTIONS.toggle_zones(self) self.st.show_zones = not self.st.show_zones end
function ACTIONS.depth_more(self) self.st.depth = math.min(150, self.st.depth + 5) end
function ACTIONS.depth_less(self) self.st.depth = math.max(0, self.st.depth - 5) end
function ACTIONS.help(self) self.st.help = not self.st.help end
function ACTIONS.open_classic(self) self:open_classic() end
function ACTIONS.close(self) self:dismiss() end
function ACTIONS.cancel(self)
    local st = self.st
    if st.help then st.help = false
    elseif st.drag then st.drag = nil
    elseif st.cat then st.cat, st.tool = nil, nil
    elseif st.inspect then st.inspect, st.selected = nil, nil
    else self:dismiss() end
end

function IsoScreen:handle_mouse(keys)
    local cx, cy = dfhack.screen.getMousePos()
    if keys._MOUSE_R_DOWN then
        ACTIONS.cancel(self)
        return true
    end
    if keys._MOUSE_R then return true end
    if keys._MOUSE_M_DOWN then
        self.mpan = {dfhack.screen.getMousePixels()}
        return true
    end
    if keys._MOUSE_L_DOWN then
        local what, idx = hud.hit(self.layout or {cats={}, tools={}}, cx or -1, cy or -1)
        if what == 'cat' then
            self:select_category(idx)
        elseif what == 'tool' then
            self.st.tool = idx
        elseif not what and self:current_tool() and self.st.hover then
            local h = self.st.hover
            self.st.drag = {a={x=h.x, y=h.y, z=h.z}, b={x=h.x, y=h.y, z=h.z}}
        elseif not what then
            local px, py = self:mouse_px()
            if px then self:inspect_at(px, py) end
        end
        self.dirty = true
        return true
    end
    return keys._MOUSE_L or keys._MOUSE_M
end

-- middle-drag panning; called every frame from onIdle
function IsoScreen:update_middle_pan()
    if not self.mpan then return end
    if df.global.enabler.mouse_mbut == 0 then
        self.mpan = nil
        return
    end
    local mx, my = dfhack.screen.getMousePixels()
    local gps = df.global.gps
    if not mx or gps.tile_pixel_x <= 0 then return end
    local tw, th = proj.tile_dims(self.cam)
    local dpx = (mx - self.mpan[1]) * CELL_W / gps.tile_pixel_x
    local dpy = (my - self.mpan[2]) * CELL_H / gps.tile_pixel_y
    local mxt, myt = -dpx / tw, -dpy / th
    if math.abs(mxt) >= 0.5 or math.abs(myt) >= 0.5 then
        proj.pan(self.cam, mxt, myt)
        self.mpan = {mx, my}
        self.dirty = true
    end
end

function IsoScreen:onIdle()
    IsoScreen.super.onIdle(self)
    self:update_middle_pan()
end

function IsoScreen:onInput(keys)
    if self:handle_mouse(keys) then return true end
    local action = input.resolve(self.keymap, keys, dfhack.internal.getModifiers())
    local fn = action and ACTIONS[action]
    if fn then
        fn(self)
        self.dirty = true
        return true
    end
    -- swallow everything else so stray keys don't reach the classic UI
    return true
end

view = view or nil

function is_shown()
    return view ~= nil and view:isActive()
end

function show()
    if is_shown() then return view:raise() end
    view = IsoScreen{}:show()
    return view
end

function hide()
    if is_shown() then view:dismiss() end
    view = nil
end
