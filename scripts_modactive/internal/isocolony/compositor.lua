--@ module = true
-- Turns a depth-sorted list of sprite placements into one texture per UI
-- grid cell. DF draws textures per grid cell, so each cell's texture is the
-- composite of every sprite fragment that overlaps it. Composites are cached
-- by a key built from (sprite id, offset) pairs, so a still camera costs no
-- new textures and a panning camera reuses most of its cells.
--
-- backend = {create(pixels, w, h) -> handle, texpos(handle) -> texpos,
--            delete(handles)}

local sprites = reqscript('internal/isocolony/sprites')

local rgba, unpack_rgba = sprites.rgba, sprites.unpack_rgba

Compositor = {}
Compositor.__index = Compositor

function new(backend, cell_w, cell_h, opts)
    opts = opts or {}
    local self = setmetatable({}, Compositor)
    self.backend = backend
    self.cell_w, self.cell_h = cell_w, cell_h
    self.budget = opts.budget or 300
    self.max_cached = opts.max_cached or 20000
    self.cache = {}
    self.count = 0
    local bg = sprites.PALETTE.sky
    self.bg = rgba(bg[1], bg[2], bg[3], 255)
    return self
end

-- blend src over an opaque dst
local function over(dst, src)
    local a = src >> 24
    if a == 255 then return src end
    local sr, sg, sb = unpack_rgba(src)
    local dr, dg, db = unpack_rgba(dst)
    local ia = 255 - a
    return rgba((sr * a + dr * ia) // 255, (sg * a + dg * ia) // 255,
                (sb * a + db * ia) // 255, 255)
end

-- composite one cell; frags is {sprite, ox, oy, sprite, ox, oy, ...} where
-- (ox, oy) is the sprite's top-left relative to the cell's top-left
function Compositor:compose(frags)
    local cw, ch = self.cell_w, self.cell_h
    local out = {}
    local bg = self.bg
    for i = 1, cw * ch do out[i] = bg end
    for i = 1, #frags, 3 do
        local s, ox, oy = frags[i], frags[i + 1], frags[i + 2]
        local spx, sw = s.px, s.w
        local x1, x2 = math.max(0, ox), math.min(cw, ox + sw) - 1
        local y1, y2 = math.max(0, oy), math.min(ch, oy + s.h) - 1
        for y = y1, y2 do
            local srow = (y - oy) * sw - ox + 1
            local drow = y * cw + 1
            for x = x1, x2 do
                local p = spx[srow + x]
                if p ~= 0 then
                    local d = drow + x
                    out[d] = over(out[d], p)
                end
            end
        end
    end
    return out
end

function Compositor:evict()
    local handles = {}
    for _, h in pairs(self.cache) do handles[#handles + 1] = h end
    if #handles > 0 and self.backend.delete then self.backend.delete(handles) end
    self.cache = {}
    self.count = 0
end

-- items: array of {sprite=, x=, y=} (pixel top-left of sprite on screen),
-- already sorted back to front. Returns a frame {cols, rows, tex = array of
-- texpos-or-false indexed by row * cols + col + 1, complete = bool}.
function Compositor:build(items, cols, rows, prev)
    local cw, ch = self.cell_w, self.cell_h
    local cells = {}
    for _, it in ipairs(items) do
        local s = it.sprite
        local sx, sy = it.x, it.y
        local c1, c2 = math.max(0, sx // cw), math.min(cols - 1, (sx + s.w - 1) // cw)
        local r1, r2 = math.max(0, sy // ch), math.min(rows - 1, (sy + s.h - 1) // ch)
        for r = r1, r2 do
            for c = c1, c2 do
                local idx = r * cols + c + 1
                local f = cells[idx]
                if not f then f = {}; cells[idx] = f end
                local n = #f
                f[n + 1], f[n + 2], f[n + 3] = s, sx - c * cw, sy - r * ch
            end
        end
    end
    if self.count > self.max_cached then
        self:evict()
        prev = nil -- its texposes belong to deleted handles
    end
    local tex, created, complete = {}, 0, true
    local backend = self.backend
    local parts = {}
    for idx = 1, cols * rows do
        local f = cells[idx]
        if not f then
            tex[idx] = false
        else
            local n = 0
            for i = 1, #f, 3 do
                parts[n + 1] = f[i].id
                parts[n + 2] = f[i + 1]
                parts[n + 3] = f[i + 2]
                n = n + 3
            end
            for i = #parts, n + 1, -1 do parts[i] = nil end
            local key = table.concat(parts, '|')
            local h = self.cache[key]
            if not h and created < self.budget then
                h = backend.create(self:compose(f), cw, ch)
                self.cache[key] = h
                self.count = self.count + 1
                created = created + 1
            end
            if h then
                tex[idx] = backend.texpos(h)
            else
                complete = false
                tex[idx] = prev and prev.cols == cols and prev.tex[idx] or false
            end
        end
    end
    return {cols=cols, rows=rows, tex=tex, complete=complete, created=created}
end
