-- A small synthetic fortress implementing the world adapter contract.
local M = {}

function M.new(opts)
    opts = opts or {}
    local W = {xmax=opts.xmax or 48, ymax=opts.ymax or 48, zmax=opts.zmax or 10}
    local surface = opts.surface or 5
    local height = opts.height or function() return surface end
    local tiles = {}
    local function key(x, y, z) return (z * 4096 + y) * 4096 + x end
    function W.set(x, y, z, t) tiles[key(x, y, z)] = t end
    function W.map_size() return W.xmax, W.ymax, W.zmax end
    function W.begin_frame() W.frames = (W.frames or 0) + 1 end
    function W.get_tile(x, y, z)
        if x < 0 or y < 0 or z < 0 or x >= W.xmax or y >= W.ymax or z >= W.zmax then return nil end
        local t = tiles[key(x, y, z)]
        if t then return t end
        local h = height(x, y)
        if z < h then
            -- rock is revealed where it borders open air, like dug or cliff faces
            local exposed = h - 2
            for _, d in ipairs{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} do
                exposed = math.min(exposed, height(x + d[1], y + d[2]))
            end
            return {shape='WALL', mat=z < h - 1 and 'STONE' or 'SOIL', special='NORMAL',
                    hidden=z < exposed, flow=0}
        elseif z == h then
            local mat = h >= (opts.rock_line or 99) and 'STONE' or 'GRASS_LIGHT'
            return {shape='FLOOR', mat=mat, special='NORMAL', flow=h <= (opts.water_line or -1) and 7 or 0}
        end
        return {shape='EMPTY', mat='AIR', special='NONE', flow=0}
    end
    W.units, W.buildings = {}, {}
    function W.units_in(x1, y1, x2, y2, z1, z2)
        local out = {}
        for _, u in ipairs(W.units) do
            if u.x >= x1 and u.x <= x2 and u.y >= y1 and u.y <= y2 and u.z >= z1 and u.z <= z2 then
                out[#out + 1] = u
            end
        end
        return out
    end
    function W.buildings_in(x1, y1, x2, y2, z1, z2)
        local out = {}
        for _, b in ipairs(W.buildings) do
            if b.z >= z1 and b.z <= z2 and b.x2 >= x1 and b.x1 <= x2 and b.y2 >= y1 and b.y1 <= y2 then
                out[#out + 1] = b
            end
        end
        return out
    end
    W.removed = {}
    function W.remove_buildings(rect, kinds)
        local n = 0
        for _, b in ipairs(W.buildings_in(rect.x1, rect.y1, rect.x2, rect.y2, rect.z, rect.z)) do
            if not kinds or kinds[b.kind] then n = n + 1; W.removed[#W.removed + 1] = b end
        end
        return n
    end
    return W
end

-- terrain outside the 40x40 fortress area: a stepped mountain to the east
-- and a river canyon to the south, so several levels are visible at once
local function sample_height(x, y)
    if y >= 42 then
        return math.max(1, math.min(5, math.abs(y - 52) - 1))
    elseif x >= 42 and x <= 50 and y >= 30 and y <= 38 then
        return 12 -- sheer-sided mesa
    elseif x >= 40 then
        local d = math.sqrt((x - 54) ^ 2 + (y - 20) ^ 2)
        return math.floor(math.max(6, 14 - d / 1.8))
    end
    return 5
end

-- a little fortress: a hill with a dug room, stairs, a tree, water, units
function M.sample()
    local W = M.new{xmax=64, ymax=64, zmax=16, height=sample_height, rock_line=11, water_line=1}
    for y = 0, 39 do
        for x = 24, 39 do
            -- hill: walls at z5, grass on top at z6
            W.set(x, y, 5, {shape='WALL', mat='STONE', special='NORMAL', flow=0})
            W.set(x, y, 6, {shape='FLOOR', mat='GRASS_DARK', special='NORMAL', flow=0})
        end
    end
    for y = 14, 20 do
        for x = 24, 30 do
            W.set(x, y, 5, {shape='FLOOR', mat='STONE', special='SMOOTH', flow=0})
        end
    end
    W.set(26, 16, 5, {shape='STAIR_UPDOWN', mat='STONE', special='NORMAL', flow=0})
    for y = 22, 24 do
        for x = 31, 33 do
            W.set(x, y, 5, {shape='WALL', mat='STONE', special='NORMAL', flow=0, dig=true})
        end
    end
    for y = 4, 8 do
        for x = 4, 10 do
            W.set(x, y, 5, {shape='FLOOR', mat='SOIL', special='NORMAL', flow=5})
        end
    end
    W.set(15, 10, 5, {shape='WALL', mat='TREE', special='NORMAL', flow=0})
    W.set(15, 10, 6, {shape='TRUNK_BRANCH', mat='TREE', special='NORMAL', flow=0})
    W.set(15, 10, 7, {shape='TWIG', mat='TREE', special='NORMAL', flow=0})
    W.set(18, 12, 5, {shape='SHRUB', mat='PLANT', special='NORMAL', flow=0})
    W.set(12, 18, 5, {shape='BOULDER', mat='STONE', special='NORMAL', flow=0})
    W.units = {
        {x=20, y=20, z=5, kind='citizen'}, {x=22, y=21, z=5, kind='citizen'},
        {x=27, y=18, z=5, kind='citizen'}, {x=8, y=14, z=5, kind='animal'},
        {x=2, y=30, z=5, kind='hostile'},
    }
    W.buildings = {
        {x1=16, y1=18, x2=18, y2=20, z=5, kind='workshop', built=true},
        {x1=12, y1=22, x2=16, y2=25, z=5, kind='stockpile', built=true},
        {x1=8, y1=26, x2=12, y2=30, z=5, kind='zone', subtype=3, built=true},
        {x1=28, y1=15, x2=28, y2=15, z=5, kind='furniture', built=true},
        {x1=20, y1=14, x2=20, y2=14, z=5, kind='furniture', built=false},
    }
    return W
end

return M
