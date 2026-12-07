--@ module = true
-- Procedurally generated isometric sprites. Pure Lua; no DF access.
--
-- A sprite is {id, w, h, ox, oy, px}. px is a flat, row-major array of
-- packed pixels (0 = transparent). The sprite's top-left corner is drawn at
-- (sx + ox, sy + oy) where (sx, sy) is the projected floor-center of its tile.
--
-- Pixels use DFHack's texture format (SDL RGBA32 on little-endian hosts):
-- r | g << 8 | b << 16 | a << 24.

function rgba(r, g, b, a)
    return (r & 0xFF) | ((g & 0xFF) << 8) | ((b & 0xFF) << 16) | (((a or 255) & 0xFF) << 24)
end

function unpack_rgba(p)
    return p & 0xFF, (p >> 8) & 0xFF, (p >> 16) & 0xFF, (p >> 24) & 0xFF
end

-- palette entries are {r, g, b}
PALETTE = {
    sky        = {24, 28, 38},
    hidden     = {22, 20, 24},
    hidden_side= {14, 13, 16},
    stone      = {128, 124, 118},
    soil       = {122, 92, 62},
    grass      = {86, 140, 58},
    grass_dry  = {150, 142, 72},
    grass_dead = {112, 100, 64},
    sand       = {200, 178, 120},
    mineral    = {152, 120, 168},
    lava       = {72, 62, 66},
    frozen     = {176, 210, 228},
    feature    = {90, 160, 180},
    construct  = {168, 160, 146},
    wood       = {136, 96, 56},
    leaves     = {58, 118, 50},
    trunk      = {92, 64, 40},
    shrub      = {74, 128, 60},
    boulder    = {110, 108, 104},
    water      = {48, 108, 200},
    magma      = {232, 98, 24},
    citizen    = {66, 150, 230},
    animal     = {196, 160, 96},
    hostile    = {214, 52, 52},
    visitor    = {196, 196, 196},
    workshop   = {150, 104, 60},
    furniture  = {176, 136, 88},
    farm       = {104, 74, 40},
    planned    = {220, 200, 120},
    designate  = {250, 214, 64},
    stockpile  = {212, 180, 110},
    hover      = {255, 255, 255},
    preview    = {90, 220, 240},
    invalid    = {240, 70, 60},
    item       = {200, 150, 80},
    fog        = {24, 28, 38},
}

ZONE_COLORS = {
    {120, 200, 120}, {200, 120, 200}, {120, 160, 230}, {230, 190, 90},
    {90, 210, 200}, {230, 120, 110}, {180, 180, 240}, {160, 220, 90},
}

-- deterministic integer hash noise in [0, 1)
function noise(x, y, seed)
    local h = (x * 374761393 + y * 668265263 + (seed or 0) * 2147483647) & 0xFFFFFFFF
    h = ((h ~ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = h ~ (h >> 16)
    return (h & 0xFFFF) / 65536
end

local function clamp8(v)
    v = math.floor(v + 0.5)
    if v < 0 then return 0 elseif v > 255 then return 255 end
    return v
end

-- scale color by brightness f, then blend toward fog by fog amount (0..1)
function shade(c, f, fog)
    fog = fog or 0
    local F = PALETTE.fog
    return {
        clamp8((c[1] * f) * (1 - fog) + F[1] * fog),
        clamp8((c[2] * f) * (1 - fog) + F[2] * fog),
        clamp8((c[3] * f) * (1 - fog) + F[3] * fog),
    }
end

local function px_of(c, a, jitter)
    jitter = jitter or 0
    return rgba(clamp8(c[1] + jitter), clamp8(c[2] + jitter), clamp8(c[3] + jitter), a or 255)
end

local function new_sprite(id, w, h, ox, oy)
    local px = {}
    for i = 1, w * h do px[i] = 0 end
    return {id=id, w=w, h=h, ox=ox, oy=oy, px=px}
end

local function set(s, x, y, p)
    if x >= 0 and y >= 0 and x < s.w and y < s.h then
        s.px[y * s.w + x + 1] = p
    end
end

-- 0 inside the diamond, 1 on its edge; nil outside. Diamond spans the
-- rectangle (0, top) .. (tw, top + th).
local function diamond(px, py, tw, th, top)
    local dx = math.abs(px + 0.5 - tw / 2) / (tw / 2)
    local dy = math.abs(py + 0.5 - top - th / 2) / (th / 2)
    local d = dx + dy
    if d > 1 then return nil end
    return d > 1 - 2.5 / th and 1 or 0
end

local cache = {}

local function ck(c)
    if type(c) == 'table' then return c[1] .. ',' .. c[2] .. ',' .. c[3] end
    return tostring(c)
end

function clear_cache()
    cache = {}
end

local function cached(id, fn)
    local s = cache[id]
    if not s then
        s = fn(id)
        cache[id] = s
    end
    return s
end

-- options: tw, th, zh are pixel tile dims; fog 0..1 darkens lower levels

-- flat diamond (floor, overlay) raised `lift` pixels above the floor plane
function floor_tile(tw, th, color, fog, opts)
    opts = opts or {}
    local alpha = opts.alpha or 255
    local lift = opts.lift or 0
    local pattern = opts.pattern or 'noise'
    local key = table.concat({'floor', tw, ck(color), fog, alpha, lift, pattern}, ':')
    return cached(key, function(id)
        local c = PALETTE[color] or color
        local s = new_sprite(id, tw, th, -tw // 2, -th // 2 - lift)
        for y = 0, th - 1 do
            for x = 0, tw - 1 do
                local e = diamond(x, y, tw, th, 0)
                if e then
                    local f = 1
                    if pattern == 'noise' then
                        f = 0.9 + 0.2 * noise(x, y, #id)
                    elseif pattern == 'stripes' then
                        if ((x + 2 * y) // math.max(2, tw // 16)) % 2 == 0 then f = 1 else f = 0.75 end
                    elseif pattern == 'outline' then
                        if e == 0 then goto continue end
                    end
                    if e == 1 then f = f * 0.8 end
                    set(s, x, y, px_of(shade(c, f, fog), alpha))
                end
                ::continue::
            end
        end
        return s
    end)
end

-- isometric box whose top face is `height` pixels above the floor plane.
-- inset (0..0.45) shrinks the footprint toward the tile center; drop lowers
-- the whole box by that many pixels (for slabs hanging below a floor).
function block(tw, th, height, top_color, side_color, fog, opts)
    opts = opts or {}
    local alpha = opts.alpha or 255
    local inset = opts.inset or 0
    local drop = opts.drop or 0
    local key = table.concat({'block', tw, height, ck(top_color), ck(side_color), fog, alpha, inset, drop}, ':')
    return cached(key, function(id)
        local tc = PALETTE[top_color] or top_color
        local sc = PALETTE[side_color] or side_color
        local bw = math.max(2, math.floor(tw * (1 - 2 * inset) + 0.5))
        bw = bw - bw % 2
        local bh = bw // 2
        local s = new_sprite(id, bw, bh + height, -bw // 2, -bh // 2 - height + drop)
        local left = shade(sc, 0.72, fog)
        local right = shade(sc, 0.52, fog)
        for y = 0, bh + height - 1 do
            for x = 0, bw - 1 do
                local e = diamond(x, y, bw, bh, 0)
                if e then
                    local f = (0.92 + 0.16 * noise(x, y, #id)) * (e == 1 and 0.85 or 1)
                    set(s, x, y, px_of(shade(tc, f, fog), alpha))
                else
                    local edge
                    if x < bw / 2 then
                        edge = bh / 2 + (x + 0.5) / 2
                    else
                        edge = bh - (x + 0.5 - bw / 2) / 2
                    end
                    if y >= edge and y < edge + height then
                        local j = math.floor(10 * noise(x, y, 7) - 5)
                        set(s, x, y, px_of(x < bw / 2 and left or right, alpha, j))
                    end
                end
            end
        end
        return s
    end)
end

-- filled ellipse centered on the tile center, raised `lift` pixels
function blob(tw, th, w_frac, h_frac, lift, color, fog, opts)
    opts = opts or {}
    local alpha = opts.alpha or 255
    local key = table.concat({'blob', tw, w_frac, h_frac, lift, ck(color), fog, alpha}, ':')
    return cached(key, function(id)
        local c = PALETTE[color] or color
        local w = math.max(2, math.floor(tw * w_frac))
        local h = math.max(2, math.floor(th * h_frac))
        local s = new_sprite(id, w, h, -w // 2, -h // 2 - lift)
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local nx = (x + 0.5 - w / 2) / (w / 2)
                local ny = (y + 0.5 - h / 2) / (h / 2)
                local d = nx * nx + ny * ny
                if d <= 1 then
                    local f = 1.1 - 0.35 * (nx + ny + 1) / 2 + 0.1 * noise(x, y, 3)
                    set(s, x, y, px_of(shade(c, f, fog), alpha))
                end
            end
        end
        return s
    end)
end

-- small upright figure for creatures
function figure(tw, th, color, fog)
    local key = table.concat({'figure', tw, ck(color), fog}, ':')
    return cached(key, function(id)
        local c = PALETTE[color] or color
        local w = math.max(4, tw // 4)
        local h = math.max(8, th)
        local s = new_sprite(id, w, h, -w // 2, -h + th // 8)
        local head = math.max(2, w // 2)
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local cx = x + 0.5 - w / 2
                if y < head then
                    local cy = y + 0.5 - head / 2
                    if cx * cx + cy * cy <= (head / 2) ^ 2 then
                        set(s, x, y, px_of(shade({236, 200, 160}, 1, fog)))
                    end
                elseif math.abs(cx) <= w / 2 - (y > h * 0.8 and 1 or 0) then
                    local f = x < w / 2 and 1 or 0.75
                    set(s, x, y, px_of(shade(c, f, fog)))
                end
            end
        end
        return s
    end)
end

-- staircase marker on a floor: alternating light/dark bands
function stairs(tw, th, dir, fog)
    local key = table.concat({'stairs', tw, dir, fog}, ':')
    return cached(key, function(id)
        local s = new_sprite(id, tw, th, -tw // 2, -th // 2)
        local base = dir == 'down' and {40, 36, 34} or PALETTE.construct
        for y = 0, th - 1 do
            for x = 0, tw - 1 do
                local e = diamond(x, y, tw, th, 0)
                if e then
                    local band = ((x - 2 * y) // math.max(2, tw // 8)) % 2
                    local f = band == 0 and 1 or 0.6
                    if dir == 'updown' and band == 1 then f = 0.35 end
                    set(s, x, y, px_of(shade(base, f, fog)))
                end
            end
        end
        return s
    end)
end

-- half-height wedge for ramps: a block with a lighter top
function ramp(tw, th, zh, color, fog)
    return block(tw, th, zh // 2, {230, 220, 190}, color, fog, {inset=0.05})
end

-- tree trunk column
function trunk(tw, th, zh, fog)
    return block(tw, th, zh, 'trunk', 'trunk', fog, {inset=0.38})
end

-- tiny dots scattered on a floor (pebbles, items)
function dots(tw, th, color, fog)
    local key = table.concat({'dots', tw, ck(color), fog}, ':')
    return cached(key, function(id)
        local c = PALETTE[color] or color
        local s = new_sprite(id, tw, th, -tw // 2, -th // 2)
        local r = math.max(1, tw // 32)
        for i = 1, 6 do
            local cx = math.floor(tw * (0.3 + 0.4 * noise(i, 1, 11)))
            local cy = math.floor(th * (0.3 + 0.4 * noise(i, 2, 11)))
            for y = cy - r, cy + r do
                for x = cx - r, cx + r do
                    set(s, x, y, px_of(shade(c, 0.9, fog)))
                end
            end
        end
        return s
    end)
end
