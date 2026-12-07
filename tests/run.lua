-- Offline test suite: lua5.3 tests/run.lua
local H = dofile((arg[0]:match('^(.*)/[^/]+$') or '.') .. '/harness.lua')
local mock = dofile(H.root .. '/tests/mock_world.lua')

local proj = reqscript('internal/isocolony/projection')
local sprites = reqscript('internal/isocolony/sprites')
local compositor = reqscript('internal/isocolony/compositor')
local scene = reqscript('internal/isocolony/scene')
local input = reqscript('internal/isocolony/input')
local config = reqscript('internal/isocolony/config')
local tools = reqscript('internal/isocolony/tools')
local hud = reqscript('internal/isocolony/hud')

H.test('projection: unproject inverts project for every rotation and zoom', function()
    for rot = 0, 3 do
        for zoom = 1, #proj.ZOOM_TILE_WIDTHS do
            local cam = proj.new_camera(20, 20, 5)
            cam.rot, cam.zoom = rot, zoom
            for _, t in ipairs{{20, 20, 5}, {13, 27, 5}, {31, 9, 3}, {0, 0, 4}} do
                local sx, sy = proj.project(cam, 960, 540, t[1], t[2], t[3])
                local x, y = proj.unproject(cam, 960, 540, sx, sy, t[3])
                H.eq(x, t[1], ('x rot=%d zoom=%d'):format(rot, zoom))
                H.eq(y, t[2], ('y rot=%d zoom=%d'):format(rot, zoom))
            end
        end
    end
end)

H.test('projection: camera tile is at screen center, east is down-right', function()
    local cam = proj.new_camera(10, 10, 3)
    local sx, sy = proj.project(cam, 800, 600, 10, 10, 3)
    H.eq(sx, 400); H.eq(sy, 300)
    local ex, ey = proj.project(cam, 800, 600, 11, 10, 3)
    H.ok(ex > sx and ey > sy, 'east should be down-right at rot 0')
    local ux, uy = proj.project(cam, 800, 600, 10, 10, 4)
    H.eq(ux, sx); H.ok(uy < sy, 'higher z should be drawn higher')
end)

H.test('projection: rotation cycles back after four steps', function()
    for _, d in ipairs{{1, 0}, {0, 1}, {-3, 2}} do
        local u, v = d[1], d[2]
        for _ = 1, 4 do u, v = proj.rotate(u, v, 1) end
        H.eq(u, d[1]); H.eq(v, d[2])
        local a, b = proj.unrotate(proj.rotate(d[1], d[2], 3), select(2, proj.rotate(d[1], d[2], 3)), 3)
        H.eq(a, d[1]); H.eq(b, d[2])
    end
end)

H.test('projection: WASD pans along screen axes in every rotation', function()
    for rot = 0, 3 do
        local cam = proj.new_camera(20, 20, 5)
        cam.rot = rot
        local x0, y0 = proj.project(cam, 800, 600, 20, 20, 5)
        proj.pan(cam, 0, -1) -- W
        local x1, y1 = proj.project(cam, 800, 600, 20, 20, 5)
        H.ok(math.abs(x1 - x0) < 1e-9, 'W should not move horizontally, rot ' .. rot)
        H.ok(y1 > y0, 'W should move the world down (camera up), rot ' .. rot)
        proj.pan(cam, 1, 1) -- D (and undo W)
        local x2, y2 = proj.project(cam, 800, 600, 20, 20, 5)
        H.ok(x2 < x0 and math.abs(y2 - y0) < 1e-9, 'D should move the world left, rot ' .. rot)
    end
end)

H.test('projection: visible bounds cover all screen corners', function()
    local cam = proj.new_camera(30, 30, 6)
    local x1, y1, x2, y2 = proj.visible_bounds(cam, 1920, 1080, 2)
    for _, c in ipairs{{0, 0}, {1919, 0}, {0, 1079}, {1919, 1079}} do
        for _, z in ipairs{6, 2} do
            local x, y = proj.unproject(cam, 1920, 1080, c[1], c[2], z)
            H.ok(x >= x1 and x <= x2 and y >= y1 and y <= y2, 'corner outside bounds')
        end
    end
end)

H.test('sprites: packing matches SDL RGBA32 little-endian and caches', function()
    local p = sprites.rgba(1, 2, 3, 4)
    H.eq(p, 0x04030201)
    local r, g, b, a = sprites.unpack_rgba(p)
    H.eq(r, 1); H.eq(g, 2); H.eq(b, 3); H.eq(a, 4)
    local s1 = sprites.block(32, 16, 16, 'stone', 'stone', 0)
    local s2 = sprites.block(32, 16, 16, 'stone', 'stone', 0)
    H.ok(s1 == s2, 'expected cached sprite')
    H.eq(#s1.px, s1.w * s1.h)
    H.eq(s1.h, 32)
    local zc = sprites.floor_tile(32, 16, {1, 2, 3}, 0, {pattern='outline'})
    H.ok(zc.id:find('1,2,3'), 'table colors should be keyed by value')
end)

H.test('sprites: block top face is opaque at center, corners transparent', function()
    local s = sprites.block(32, 16, 16, 'stone', 'stone', 0)
    H.ok(s.px[8 * s.w + 16 + 1] ~= 0, 'top center opaque')
    H.eq(s.px[1], 0, 'top-left corner transparent')
    H.ok(s.px[24 * s.w + 2 + 1] ~= 0, 'left face opaque')
end)

local function fake_backend()
    local B = {created=0, deleted=0}
    function B.create(px, w, h)
        assert(#px == w * h)
        B.created = B.created + 1
        return {id=B.created, px=px}
    end
    function B.texpos(h) return 1000 + h.id end
    function B.delete(hs) B.deleted = B.deleted + #hs end
    return B
end

H.test('compositor: caches cell textures and respects budget', function()
    local B = fake_backend()
    local comp = compositor.new(B, 8, 12, {budget=5})
    local s = sprites.block(32, 16, 16, 'stone', 'stone', 0)
    local items = {{sprite=s, x=0, y=0}}
    local f1 = comp:build(items, 10, 10)
    H.eq(f1.created, 5); H.eq(f1.complete, false)
    local f2 = comp:build(items, 10, 10, f1)
    H.eq(f2.complete, false)
    H.ok(f2.tex[1] ~= false, 'cells from the previous frame are reused')
    f2 = comp:build(items, 10, 10, f2)
    H.eq(f2.complete, true)
    H.eq(B.created, 12, 'block covers 4x3 cells')
    local f3 = comp:build(items, 10, 10, f2)
    H.eq(f3.created, 0, 'still camera should create nothing')
    H.eq(f3.tex[11 * 0 + 1] ~= false, true)
    H.eq(f3.tex[5], false, 'empty cell')
end)

H.test('compositor: alpha blending composites over background', function()
    local B = fake_backend()
    local comp = compositor.new(B, 8, 12)
    local s = sprites.floor_tile(8, 4, {255, 0, 0}, 0, {alpha=128, pattern='flat'})
    local px = comp:compose({s, 0, 0})
    local r, _, _, a = sprites.unpack_rgba(px[2 * 8 + 4 + 1])
    H.eq(a, 255)
    H.ok(r > 100 and r < 160, 'half red, got ' .. r)
end)

H.test('scene: builds sorted items for the sample fortress', function()
    local W = mock.sample()
    local sc = scene.new()
    local cam = proj.new_camera(20, 20, 5)
    local items = sc:build(cam, 960, 540, W, {depth=4})
    H.ok(#items > 500, 'expected many sprites, got ' .. #items)
    for i = 2, #items do
        local a, b = items[i - 1], items[i]
        H.ok(a.d < b.d or (a.d == b.d and (a.layer < b.layer or (a.layer == b.layer and a.seq < b.seq))),
             'items not sorted at ' .. i)
    end
    local units = 0
    for _, it in ipairs(items) do if it.sprite.id:find('^figure') then units = units + 1 end end
    H.eq(units, 5, 'all sample units stand on visible surfaces')
end)

H.test('scene: hidden tiles below the surface are never scanned past', function()
    local W = mock.new{surface=5}
    local sc = scene.new()
    local cam = proj.new_camera(20, 20, 5)
    sc:build(cam, 400, 300, W, {depth=5})
    H.eq(sc.surf[scene.tile_key(20, 20, 0)], 5)
    local cam2 = proj.new_camera(20, 20, 2)
    sc:build(cam2, 400, 300, W, {depth=5})
    H.eq(sc.surf[scene.tile_key(20, 20, 0)], 2, 'hidden rock at the cut level is the surface')
end)

H.test('scene: terrain at many levels below the cut is drawn, with full cliff faces', function()
    local W = mock.sample()
    local sc = scene.new()
    for rot = 0, 3 do
        local cam = proj.new_camera(40, 40, 15)
        cam.rot, cam.zoom = rot, 1
        local items = sc:build(cam, 1280, 720, W, {})
        local levels, stacks = {}, {}
        for _, it in ipairs(items) do
            if it.sprite.id:find('^block') then
                levels[it.tz] = true
                local k = it.tx .. ',' .. it.ty
                stacks[k] = (stacks[k] or 0) + 1
            end
        end
        H.ok(levels[0] and levels[13], 'expected canyon floor and mountain top, rot ' .. rot)
        local tallest = 0
        for _, n in pairs(stacks) do tallest = math.max(tallest, n) end
        H.ok(tallest >= 4, 'expected a multi-level cliff face, rot ' .. rot)
    end
end)

H.test('scene: pick returns the visible surface tile under the mouse', function()
    local W = mock.sample()
    local sc = scene.new()
    for rot = 0, 3 do
        local cam = proj.new_camera(20, 20, 6)
        cam.rot = rot
        sc:build(cam, 960, 540, W, {depth=4})
        -- grass floor at z=5 west of the hill; viewed from z=6
        local sx, sy = proj.project(cam, 960, 540, 18, 22, 5)
        local p = sc:pick(sx, sy)
        H.eq(p.x, 18, 'pick x rot ' .. rot); H.eq(p.y, 22); H.eq(p.z, 5)
        -- hilltop grass at z=6
        sx, sy = proj.project(cam, 960, 540, 26, 20, 6)
        p = sc:pick(sx, sy)
        H.eq(p.x, 26); H.eq(p.y, 20); H.eq(p.z, 6)
    end
end)

H.test('scene: pick_ref finds units and buildings', function()
    local W = mock.sample()
    local sc = scene.new()
    local cam = proj.new_camera(20, 20, 5)
    sc:build(cam, 960, 540, W, {depth=4})
    local sx, sy = proj.project(cam, 960, 540, 20, 20, 5)
    local ref = sc:pick_ref(math.floor(sx), math.floor(sy) - 4)
    H.ok(ref and ref.kind == 'citizen', 'expected citizen under cursor')
    sx, sy = proj.project(cam, 960, 540, 17, 19, 5)
    ref = sc:pick_ref(math.floor(sx), math.floor(sy) - 2)
    H.ok(ref and ref.kind == 'workshop', 'expected workshop under cursor')
end)

H.test('input: resolves keys, modifiers and chars', function()
    local cfg = config.merged()
    local km = input.compile(cfg.bindings)
    H.eq(input.resolve(km, {CUSTOM_W=true}, {}), 'pan_up')
    H.eq(input.resolve(km, {CUSTOM_SHIFT_W=true}, {shift=true}), 'pan_up_fast')
    H.eq(input.resolve(km, {CONTEXT_SCROLL_UP=true}, {}), 'zoom_in')
    H.eq(input.resolve(km, {CONTEXT_SCROLL_UP=true}, {shift=true}), 'layer_up')
    H.eq(input.resolve(km, {CONTEXT_SCROLL_DOWN=true}, {shift=true}), 'layer_down')
    H.eq(input.resolve(km, {CUSTOM_Q=true}, {}), 'rotate_ccw')
    H.eq(input.resolve(km, {CUSTOM_E=true}, {}), 'rotate_cw')
    H.eq(input.resolve(km, {_STRING=32}, {}), 'pause')
    H.eq(input.resolve(km, {_STRING=string.byte('2')}, {}), 'speed_2')
    H.eq(input.resolve(km, {LEAVESCREEN=true}, {}), 'cancel')
    H.eq(input.resolve(km, {CUSTOM_CTRL_I=true}, {ctrl=true}), 'close')
    H.eq(input.resolve(km, {CUSTOM_K=true}, {}), nil)
end)

H.test('input: every default binding names a known action and labels render', function()
    local cfg = config.merged()
    for action in pairs(cfg.bindings) do
        H.ok(input.label(cfg.bindings, action) ~= '', 'no label for ' .. action)
    end
    H.eq(input.label(cfg.bindings, 'pause'), 'Space')
    H.eq(input.label(cfg.bindings, 'layer_up'), 'Shift-Wheel up')
end)

H.test('config: user overrides merge without dropping defaults', function()
    local cfg = config.merged{depth=9, bindings={rotate_cw={'CUSTOM_P'}}}
    H.eq(cfg.depth, 9)
    H.eq(cfg.bindings.rotate_cw[1], 'CUSTOM_P')
    H.eq(cfg.bindings.rotate_ccw[1], 'CUSTOM_Q')
    H.eq(cfg.wall_mode, 'low')
end)

H.test('tools: every tool key exists in the quickfort databases', function()
    local valid = {dig={}, build={}, place={}, zone={}}
    -- keys verified against DFHack scripts/internal/quickfort/*.lua
    for k in ('d h u j i r z t p s e F T v M n x'):gmatch('%S+') do valid.dig[k] = true end
    local build_keys = 'a b c n d x H W G B f h r s t l y Y D I S m v j A R N F p o O k '
        .. 'we wq wM wo wk wb wc wf wv wj wm wu wn wr ws wt wl ww wz wh wy wd wS wp '
        .. 'ew es el eg ea ek en Cw CW Cf Cr Cu Cd Cx CF Ts Tw Tl Tp Tc TS'
    for k in build_keys:gmatch('%S+') do valid.build[k] = true end
    for k in ('a f u n y r s w e b h l z S g p d c'):gmatch('%S+') do valid.place[k] = true end
    for k in ('m b h n p w j f s o D B a d t T g c'):gmatch('%S+') do valid.zone[k] = true end
    local n = 0
    for _, cat in ipairs(tools.CATEGORIES) do
        for _, t in ipairs(cat.tools) do
            if t.mode ~= 'remove' then
                H.ok(valid[t.mode][t.key], ('bad %s key %s (%s)'):format(t.mode, t.key, t.label))
                n = n + 1
            end
        end
    end
    H.ok(n > 80, 'expected a full toolset')
end)

H.test('tools: area tools fill the rectangle, fixed tools place one centered cell', function()
    local mine = tools.CATEGORIES[1].tools[1]
    local r = tools.tool_rect(mine, {x=5, y=9, z=3}, {x=2, y=7, z=3})
    H.eq(r.x1, 2); H.eq(r.y1, 7); H.eq(r.x2, 5); H.eq(r.y2, 9)
    local grid, pos = tools.make_grid(mine, r, 4)
    H.eq(pos.z, 3)
    local cells = 0
    for _, row in pairs(grid[0]) do for _, v in pairs(row) do cells = cells + 1; H.eq(v, 'd4') end end
    H.eq(cells, 12)
    local carp = tools.CATEGORIES[2].tools[1]
    r = tools.tool_rect(carp, nil, {x=10, y=10, z=3})
    H.eq(r.x1, 9); H.eq(r.x2, 11)
    grid = tools.make_grid(carp, r, 4)
    H.eq(grid[0][10][10], 'wc')
    local count = 0
    for _, row in pairs(grid[0]) do for _ in pairs(row) do count = count + 1 end end
    H.eq(count, 1)
end)

H.test('tools: apply calls quickfort with absolute coordinates and summarizes', function()
    local got
    local qf = {apply_blueprint=function(p)
        got = p
        return {dig_designated={label='Tiles designated for digging', value=6}, other={label='x', value=0}}
    end}
    local tool = tools.CATEGORIES[1].tools[1]
    local msg = tools.apply(tool, {x1=1, y1=1, x2=3, y2=2, z=4}, {quickfort=qf, priority=3})
    H.eq(got.mode, 'dig'); H.eq(got.pos.z, 4); H.eq(got.data[0][2][3], 'd3')
    H.eq(msg, 'Tiles designated for digging: 6')
    local W = mock.sample()
    local remove = tools.CATEGORIES[#tools.CATEGORIES].tools[2]
    msg = tools.apply(remove, {x1=0, y1=0, x2=39, y2=39, z=5}, {world=W})
    H.eq(msg, 'Removed 1')
end)

H.test('hud: layout and hit-testing agree', function()
    local cfg = config.merged()
    local L = hud.layout(160, 50, tools.CATEGORIES, cfg.bindings, {cat=3, tool=2})
    H.eq(#L.cats, #tools.CATEGORIES)
    H.ok(L.tool_rows >= 1)
    for _, b in ipairs(L.cats) do
        local what, idx = hud.hit(L, b.x1, b.y)
        H.eq(what, 'cat'); H.eq(idx, b.index)
        H.ok(b.x2 < 160, 'category bar overflows')
    end
    for _, b in ipairs(L.tools) do
        local what, idx = hud.hit(L, b.x2, b.y)
        H.eq(what, 'tool'); H.eq(idx, b.index)
        H.ok(b.x2 < 159 and b.y < 49, 'tool button off screen')
    end
    H.eq(hud.hit(L, 80, 20), nil)
    H.ok(#hud.help_lines(cfg.bindings) > 10)
end)

print(('\n%d passed, %d failed'):format(H.passed, H.failed))
os.exit(H.failed == 0 and 0 or 1)
