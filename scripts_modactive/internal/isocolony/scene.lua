--@ module = true
-- Builds the depth-sorted sprite list for one frame from a world adapter
-- (see world.lua for the adapter contract; tests use a mock).

local proj = reqscript('internal/isocolony/projection')
local sprites = reqscript('internal/isocolony/sprites')

local FLOORLIKE = {
    FLOOR=true, BOULDER=true, PEBBLES=true, STAIR_UP=true, STAIR_DOWN=true,
    STAIR_UPDOWN=true, RAMP=true, SAPLING=true, SHRUB=true, ENDLESS_PIT=true,
}
local SOLID = {WALL=true, FORTIFICATION=true}
local TREE_PARTS = {BRANCH=true, TWIG=true, TRUNK_BRANCH=true}

local MAT_COLORS = {
    STONE='stone', SOIL='soil', GRASS_LIGHT='grass', GRASS_DARK='grass',
    GRASS_DRY='grass_dry', GRASS_DEAD='grass_dead', MINERAL='mineral',
    LAVA_STONE='lava', FROZEN_LIQUID='frozen', FEATURE='feature',
    CONSTRUCTION='construct', PLANT='grass', TREE='wood', ROOT='soil',
    MUSHROOM='mineral', CAMPFIRE='magma', FIRE='magma', ASHES='hidden',
    DRIFTWOOD='wood', POOL='water', BROOK='water', RIVER='water',
}

function material_color(t)
    if t.special == 'SMOOTH' and t.mat ~= 'CONSTRUCTION' then
        return t.mat == 'MINERAL' and 'mineral' or 'construct'
    end
    if t.mat == 'SOIL' and t.sandy then return 'sand' end
    return MAT_COLORS[t.mat] or 'stone'
end

function tile_key(x, y, z)
    return (z * 4096 + y) * 4096 + x
end

Scene = {}
Scene.__index = Scene

function new()
    return setmetatable({surf={}, items={}}, Scene)
end

local function sort_items(items)
    table.sort(items, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.layer ~= b.layer then return a.layer < b.layer end
        return a.seq < b.seq
    end)
end

-- Everything below the cut level (cam.z) is drawn down to the first solid
-- tile in each column, so hills, valleys and cliffs several levels apart are
-- visible at once; opts.depth only caps how far down a column is scanned.
-- opts: depth (max levels below cam.z), wall_mode ('low' | 'full'),
--       hover {x,y,z}, preview {x1,y1,x2,y2,z,valid}, show_zones (bool)
function Scene:build(cam, sw, sh, W, opts)
    opts = opts or {}
    local tw, th, zh = proj.tile_dims(cam)
    local zdepth = opts.depth or 40
    local zmin = math.max(0, cam.z - zdepth)
    local top_h = opts.wall_mode == 'full' and zh or math.max(2, zh // 4)
    local xmax, ymax = W.map_size()
    local x1, y1, x2, y2 = proj.visible_bounds(cam, sw, sh, zmin)
    x1, y1 = math.max(0, x1), math.max(0, y1)
    x2, y2 = math.min(xmax - 1, x2), math.min(ymax - 1, y2)
    self.bounds = {x1, y1, x2, y2, zmin, cam.z}
    if W.begin_frame then W.begin_frame() end

    local items, seq = {}, 0
    local surf, top = {}, {}
    local rot = cam.rot
    local function add(sprite, x, y, z, d, layer, ref)
        local sx, sy = proj.project(cam, sw, sh, x, y, z)
        local u, v = proj.rotate(x, y, rot)
        seq = seq + 1
        items[seq] = {
            sprite=sprite, x=math.floor(sx + sprite.ox), y=math.floor(sy + sprite.oy),
            d=u + v + d, layer=layer, seq=seq, ref=ref, tx=x, ty=y, tz=z,
        }
    end
    -- fade with depth below the highest visible ground, not below the cut, so
    -- a camera parked above the terrain doesn't dim everything
    local ztop = zmin
    for y = y1, y2, 4 do
        for x = x1, x2, 4 do
            for z = cam.z, ztop + 1, -1 do
                local t = W.get_tile(x, y, z)
                if t and t.shape ~= 'EMPTY' then ztop = z; break end
            end
        end
    end
    local function fog(z) return math.min(0.55, math.max(0, ztop - z) * 0.05) end

    local function solid(t) return t and (t.hidden or (SOLID[t.shape] and t.mat ~= 'TREE')) end
    local function open(t) return t and not t.hidden and not (SOLID[t.shape] and t.mat ~= 'TREE') end
    -- the two neighbours whose faces point at the viewer in this rotation
    local fx1, fy1 = proj.unrotate(1, 0, rot)
    local fx2, fy2 = proj.unrotate(0, 1, rot)
    -- cliff faces: keep stacking solid blocks under a column top while a
    -- viewer-facing neighbour is open at that level
    local function cliff(x, y, z)
        for zz = z, zmin, -1 do
            local t = W.get_tile(x, y, zz)
            if not solid(t) then return end
            if not (open(W.get_tile(x + fx1, y + fy1, zz)) or open(W.get_tile(x + fx2, y + fy2, zz))) then
                return
            end
            local c = t.hidden and 'hidden' or material_color(t)
            add(sprites.block(tw, th, zh, c, t.hidden and 'hidden_side' or c, fog(zz)), x, y, zz, zz, 0)
        end
    end
    local margin = 3 * zh + th

    for y = y1, y2 do
        for x = x1, x2 do
            local sx0, sy0 = proj.project(cam, sw, sh, x, y, cam.z)
            if sx0 > -tw and sx0 < sw + tw then
                for z = cam.z, zmin, -1 do
                    -- lower levels only move further down the screen
                    if sy0 + (cam.z - z) * zh - margin > sh then break end
                    local t = W.get_tile(x, y, z)
                    if not t then break end
                    local f = fog(z)
                    local k = tile_key(x, y, 0)
                    local shape = t.shape
                    if t.hidden then
                        local h = z == cam.z and top_h or zh
                        add(sprites.block(tw, th, h, 'hidden', 'hidden_side', f), x, y, z, z, 0)
                        if not surf[k] then surf[k], top[k] = z, h end
                        cliff(x, y, z - 1)
                        break
                    elseif SOLID[shape] and t.mat == 'TREE' then
                        add(sprites.trunk(tw, th, zh, f), x, y, z, z, 2)
                    elseif SOLID[shape] then
                        local h = z == cam.z and top_h or zh
                        local c = material_color(t)
                        add(sprites.block(tw, th, h, c, c, f), x, y, z, z, 0)
                        if t.dig then
                            add(sprites.floor_tile(tw, th, 'designate', f, {alpha=150, lift=h, pattern='stripes'}),
                                x, y, z, z, 5)
                        end
                        if not surf[k] then
                            if z == cam.z then
                                surf[k], top[k] = z, h
                            else
                                surf[k], top[k] = z + 1, 0
                            end
                        end
                        cliff(x, y, z - 1)
                        break
                    elseif FLOORLIKE[shape] then
                        local c = material_color(t)
                        local below = W.get_tile(x, y, z - 1)
                        local solid_below = below and (SOLID[below.shape] or below.hidden) and below.mat ~= 'TREE'
                        if solid_below then
                            local bc = below.hidden and 'hidden_side' or material_color(below)
                            add(sprites.block(tw, th, zh, c, bc, f), x, y, z - 1, z - 1, 0)
                        else
                            -- thin slab so floors over open space still show an edge
                            local slab = math.max(1, zh // 4)
                            add(sprites.block(tw, th, slab, c, 'hidden_side', f, {drop=slab}), x, y, z, z - 1, 0)
                        end
                        if shape == 'STAIR_UP' then
                            add(sprites.stairs(tw, th, 'up', f), x, y, z, z - 1, 1)
                        elseif shape == 'STAIR_DOWN' then
                            add(sprites.stairs(tw, th, 'down', f), x, y, z, z - 1, 1)
                        elseif shape == 'STAIR_UPDOWN' then
                            add(sprites.stairs(tw, th, 'updown', f), x, y, z, z - 1, 1)
                        elseif shape == 'RAMP' then
                            add(sprites.ramp(tw, th, zh, c, f), x, y, z, z, 2)
                        elseif shape == 'BOULDER' then
                            add(sprites.blob(tw, th, 0.5, 0.9, th // 4, 'boulder', f), x, y, z, z, 2)
                        elseif shape == 'PEBBLES' then
                            add(sprites.dots(tw, th, 'boulder', f), x, y, z, z - 1, 1)
                        elseif shape == 'SHRUB' then
                            add(sprites.blob(tw, th, 0.5, 0.9, th // 4, 'shrub', f), x, y, z, z, 2)
                        elseif shape == 'SAPLING' then
                            add(sprites.blob(tw, th, 0.25, 0.6, th // 4, 'leaves', f), x, y, z, z, 2)
                        elseif shape == 'ENDLESS_PIT' then
                            add(sprites.floor_tile(tw, th, 'hidden', f), x, y, z, z - 1, 1)
                        end
                        if t.flow and t.flow > 0 then
                            add(sprites.floor_tile(tw, th, t.magma and 'magma' or 'water', f,
                                    {alpha=170, lift=t.flow * zh // 7, pattern='flat'}), x, y, z, z, 3)
                        end
                        if t.item then
                            add(sprites.dots(tw, th, 'item', f), x, y, z, z - 1, 2)
                        end
                        if t.dig then
                            add(sprites.floor_tile(tw, th, 'designate', f, {alpha=130, pattern='stripes'}),
                                x, y, z, z - 1, 5)
                        end
                        if not surf[k] then surf[k], top[k] = z, 0 end
                        -- keep scanning under floors that hang over open space
                        -- (rooms behind a cliff face show through)
                        if solid_below then
                            cliff(x, y, z - 2)
                            break
                        end
                    elseif TREE_PARTS[shape] then
                        if shape == 'TRUNK_BRANCH' then
                            add(sprites.trunk(tw, th, zh, f), x, y, z, z, 2)
                        end
                        add(sprites.blob(tw, th, 0.9, 1.6, zh // 2, 'leaves', f, {alpha=230}), x, y, z, z, 3)
                        if t.dig then
                            add(sprites.floor_tile(tw, th, 'designate', f,
                                    {alpha=150, lift=zh // 2, pattern='stripes'}),
                                x, y, z, z, 6)
                        end
                    elseif t.flow and t.flow > 0 then
                        add(sprites.floor_tile(tw, th, t.magma and 'magma' or 'water', f,
                                {alpha=170, lift=t.flow * zh // 7, pattern='flat'}), x, y, z, z, 3)
                    end
                end
            end
        end
    end

    local function visible_at(x, y, z)
        local s = surf[tile_key(x, y, 0)]
        return not s or z >= s
    end

    for _, b in ipairs(W.buildings_in and W.buildings_in(x1, y1, x2, y2, zmin, cam.z) or {}) do
        local f = fog(b.z)
        for by = math.max(y1, b.y1), math.min(y2, b.y2) do
            for bx = math.max(x1, b.x1), math.min(x2, b.x2) do
                if visible_at(bx, by, b.z) and (not b.contains or b.contains(bx, by)) then
                    local kind = b.kind
                    if kind == 'stockpile' then
                        add(sprites.floor_tile(tw, th, 'stockpile', f, {alpha=110, pattern='stripes'}),
                            bx, by, b.z, b.z - 1, 2, b)
                    elseif kind == 'zone' then
                        if opts.show_zones ~= false then
                            local zc = sprites.ZONE_COLORS[(b.subtype or 0) % #sprites.ZONE_COLORS + 1]
                            add(sprites.floor_tile(tw, th, zc, f, {alpha=200, pattern='outline'}),
                                bx, by, b.z, b.z - 1, 2, b)
                        end
                    elseif kind == 'farm' or kind == 'road' or kind == 'bridge' then
                        add(sprites.floor_tile(tw, th, kind == 'farm' and 'farm' or 'construct', f,
                                {alpha=b.built and 255 or 120, pattern='stripes'}), bx, by, b.z, b.z - 1, 1, b)
                    elseif kind == 'workshop' then
                        add(sprites.block(tw, th, zh // 2, b.built and 'workshop' or 'planned', 'workshop', f,
                                {inset=0.04, alpha=b.built and 255 or 140}), bx, by, b.z, b.z, 3, b)
                    else
                        add(sprites.block(tw, th, zh // 3, b.built and 'furniture' or 'planned', 'furniture', f,
                                {inset=0.28, alpha=b.built and 255 or 140}), bx, by, b.z, b.z, 3, b)
                    end
                end
            end
        end
    end

    for _, u in ipairs(W.units_in and W.units_in(x1, y1, x2, y2, zmin, cam.z) or {}) do
        if visible_at(u.x, u.y, u.z) then
            add(sprites.figure(tw, th, u.kind, fog(u.z)), u.x, u.y, u.z, u.z, 4, u)
        end
    end

    local function overlay(x, y, z, color, pattern, alpha)
        local k = tile_key(x, y, 0)
        local lift = (surf[k] == z and top[k]) or 0
        add(sprites.floor_tile(tw, th, color, fog(z), {alpha=alpha, lift=lift, pattern=pattern}),
            x, y, z, lift > 0 and z or z - 1, 7)
    end
    local p = opts.preview
    if p then
        for py = math.max(y1, p.y1), math.min(y2, p.y2) do
            for px = math.max(x1, p.x1), math.min(x2, p.x2) do
                overlay(px, py, p.z, p.valid == false and 'invalid' or 'preview', 'flat', 120)
            end
        end
    end
    local h = opts.hover
    if h then overlay(h.x, h.y, h.z, 'hover', 'outline', 255) end

    sort_items(items)
    self.items, self.surf, self.top = items, surf, top
    self.cam = {x=cam.x, y=cam.y, z=cam.z, rot=cam.rot, zoom=cam.zoom}
    self.sw, self.sh, self.zmin = sw, sh, zmin
    return items
end

-- map tile under texture-pixel position (px, py), using the visible surface
function Scene:pick(px, py)
    local cam = self.cam
    if not cam then return nil end
    for z = cam.z, self.zmin, -1 do
        local x, y = proj.unproject(cam, self.sw, self.sh, px, py, z)
        local s = self.surf[tile_key(x, y, 0)]
        if s == z then return {x=x, y=y, z=z} end
    end
    local x, y = proj.unproject(cam, self.sw, self.sh, px, py, cam.z)
    return {x=x, y=y, z=cam.z}
end

-- topmost unit/building sprite reference covering a pixel
function Scene:pick_ref(px, py)
    for i = #self.items, 1, -1 do
        local it = self.items[i]
        if it.ref and px >= it.x and py >= it.y and px < it.x + it.sprite.w and py < it.y + it.sprite.h then
            local p = it.sprite.px[(py - it.y) * it.sprite.w + (px - it.x) + 1]
            if p ~= 0 then return it.ref end
        end
    end
end
