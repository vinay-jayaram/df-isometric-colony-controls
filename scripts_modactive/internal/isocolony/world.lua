--@ module = true
-- Live DF world adapter used by the scene. The same contract is implemented
-- by tests/mock_world.lua so rendering logic can be tested without DF:
--   map_size() -> xmax, ymax, zmax
--   begin_frame()
--   get_tile(x, y, z) -> {shape, mat, special, hidden, dig, flow, magma, item} | nil
--   units_in(x1, y1, x2, y2, z1, z2) -> {{x, y, z, kind, ref}, ...}
--   buildings_in(x1, y1, x2, y2, z1, z2) ->
--       {{x1, y1, x2, y2, z, kind, subtype, built, contains(x, y), ref}, ...}

local tt_cache = {}

local function tile_info(tt)
    local i = tt_cache[tt]
    if not i then
        local a = df.tiletype.attrs[tt]
        i = {
            shape=df.tiletype_shape[a.shape] or 'NONE',
            mat=df.tiletype_material[a.material] or 'NONE',
            special=df.tiletype_special[a.special] or 'NONE',
        }
        tt_cache[tt] = i
    end
    return i
end

function map_size()
    return dfhack.maps.getTileSize()
end

local blocks = {}

function begin_frame()
    blocks = {}
end

local function block_at(x, y, z)
    local k = ((z * 256) + (y >> 4)) * 256 + (x >> 4)
    local b = blocks[k]
    if b == nil then
        b = dfhack.maps.getTileBlock(x, y, z) or false
        blocks[k] = b
    end
    return b
end

function get_tile(x, y, z)
    if x < 0 or y < 0 or z < 0 then return nil end
    local b = block_at(x, y, z)
    if not b then return nil end
    local lx, ly = x & 15, y & 15
    local info = tile_info(b.tiletype[lx][ly])
    local d = b.designation[lx][ly]
    local lt = d.liquid_type
    return {
        shape=info.shape, mat=info.mat, special=info.special,
        hidden=d.hidden,
        dig=d.dig ~= 0 or d.smooth ~= 0,
        flow=d.flow_size,
        magma=lt == true or lt == 1,
        item=b.occupancy[lx][ly].item,
    }
end

local function unit_kind(u)
    if dfhack.units.isCitizen(u) then return 'citizen' end
    if dfhack.units.isDanger(u) then return 'hostile' end
    if dfhack.units.isAnimal(u) then return 'animal' end
    return 'visitor'
end

function units_in(x1, y1, x2, y2, z1, z2)
    local out = {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isActive(u) and not dfhack.units.isHidden(u) then
            local x, y, z = dfhack.units.getPosition(u)
            if x and x >= x1 and x <= x2 and y >= y1 and y <= y2 and z >= z1 and z <= z2 then
                out[#out + 1] = {x=x, y=y, z=z, kind=unit_kind(u), ref={unit=u}}
            end
        end
    end
    return out
end

local KIND_BY_TYPE = {
    Stockpile='stockpile', Civzone='zone', Workshop='workshop', Furnace='workshop',
    TradeDepot='workshop', FarmPlot='farm', RoadPaved='road', RoadDirt='road',
    Bridge='bridge', Construction='construction', SiegeEngine='workshop',
}

function buildings_in(x1, y1, x2, y2, z1, z2)
    local out = {}
    for _, b in ipairs(df.global.world.buildings.all) do
        if b.z >= z1 and b.z <= z2 and b.x2 >= x1 and b.x1 <= x2 and b.y2 >= y1 and b.y1 <= y2 then
            local tname = df.building_type[b:getType()] or ''
            local kind = KIND_BY_TYPE[tname] or 'furniture'
            local subtype = kind == 'zone' and b.type or b:getSubtype()
            out[#out + 1] = {
                x1=b.x1, y1=b.y1, x2=b.x2, y2=b.y2, z=b.z, kind=kind,
                subtype=subtype,
                built=b:getBuildStage() >= b:getMaxBuildStage(),
                contains=function(x, y) return dfhack.buildings.containsTile(b, x, y) end,
                ref={building=b},
            }
        end
    end
    return out
end

-- short description lines for the inspector panel
function describe(ref, tile_pos)
    local lines = {}
    if ref and ref.unit then
        local u = ref.unit
        lines[#lines + 1] = dfhack.units.getReadableName(u)
        lines[#lines + 1] = dfhack.units.getProfessionName(u)
        local job = u.job.current_job
        lines[#lines + 1] = job and ('Job: ' .. dfhack.job.getName(job)) or 'Job: none'
    elseif ref and ref.building then
        local b = ref.building
        lines[#lines + 1] = dfhack.buildings.getName(b)
        local built = b:getBuildStage() >= b:getMaxBuildStage()
        lines[#lines + 1] = built and 'Built' or 'Awaiting construction'
    elseif tile_pos then
        local t = get_tile(tile_pos.x, tile_pos.y, tile_pos.z)
        if t then
            lines[#lines + 1] = ('%d, %d, %d'):format(tile_pos.x, tile_pos.y, tile_pos.z)
            if t.hidden then
                lines[#lines + 1] = 'Unexplored'
            else
                lines[#lines + 1] = t.mat:lower() .. ' ' .. t.shape:lower()
                if t.flow > 0 then
                    lines[#lines + 1] = (t.magma and 'Magma ' or 'Water ') .. t.flow .. '/7'
                end
            end
        end
    end
    return lines
end

function remove_buildings(rect, kinds)
    local n = 0
    for _, b in ipairs(buildings_in(rect.x1, rect.y1, rect.x2, rect.y2, rect.z, rect.z)) do
        if not kinds or kinds[b.kind] then
            dfhack.buildings.deconstruct(b.ref.building)
            n = n + 1
        end
    end
    return n
end
