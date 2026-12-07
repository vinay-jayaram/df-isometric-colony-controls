--@ module = true
-- Toolbar categories and tools. Each tool maps to a quickfort mode and key,
-- so the actual designation and building placement is done by DFHack's
-- quickfort engine (the same code path as gui/quickfort and gui/design).

-- footprint for fixed-size buildings (quickfort centers them on the cursor)
local W3 = {w=3, h=3}

CATEGORIES = {
    {id='dig', label='Dig', tools={
        {label='Mine', mode='dig', key='d'},
        {label='Channel', mode='dig', key='h'},
        {label='Up/down stair', mode='dig', key='i'},
        {label='Up stair', mode='dig', key='u'},
        {label='Down stair', mode='dig', key='j'},
        {label='Ramp', mode='dig', key='r'},
        {label='Chop trees', mode='dig', key='t'},
        {label='Gather plants', mode='dig', key='p'},
        {label='Smooth', mode='dig', key='s'},
        {label='Engrave', mode='dig', key='e'},
        {label='Carve fortification', mode='dig', key='F'},
        {label='Remove construction', mode='dig', key='n'},
        {label='Cancel designation', mode='dig', key='x'},
    }},
    {id='workshop', label='Workshops', tools={
        {label='Carpenter', mode='build', key='wc', size=W3},
        {label='Mason', mode='build', key='wm', size=W3},
        {label='Craftsdwarf', mode='build', key='wr', size=W3},
        {label='Still', mode='build', key='wl', size=W3},
        {label='Kitchen', mode='build', key='wz', size=W3},
        {label='Butcher', mode='build', key='wu', size=W3},
        {label='Farmer', mode='build', key='ww', size=W3},
        {label='Fishery', mode='build', key='wh', size=W3},
        {label='Tanner', mode='build', key='wn', size=W3},
        {label='Leather works', mode='build', key='we', size=W3},
        {label='Loom', mode='build', key='wo', size=W3},
        {label='Clothier', mode='build', key='wk', size=W3},
        {label='Mechanic', mode='build', key='wt', size=W3},
        {label='Jeweler', mode='build', key='wj', size=W3},
        {label='Bowyer', mode='build', key='wb', size=W3},
        {label='Metalsmith', mode='build', key='wf', size=W3},
        {label='Ashery', mode='build', key='wy', size=W3},
        {label='Wood furnace', mode='build', key='ew', size=W3},
        {label='Smelter', mode='build', key='es', size=W3},
        {label='Kiln', mode='build', key='ek', size=W3},
        {label='Glass furnace', mode='build', key='eg', size=W3},
        {label='Trade depot', mode='build', key='D', size={w=5, h=5}},
    }},
    {id='furniture', label='Furniture', tools={
        {label='Bed', mode='build', key='b'},
        {label='Table', mode='build', key='t'},
        {label='Chair', mode='build', key='c'},
        {label='Door', mode='build', key='d'},
        {label='Cabinet', mode='build', key='f'},
        {label='Container', mode='build', key='h'},
        {label='Statue', mode='build', key='s'},
        {label='Coffin', mode='build', key='n'},
        {label='Armor stand', mode='build', key='a'},
        {label='Weapon rack', mode='build', key='r'},
        {label='Well', mode='build', key='l'},
        {label='Floor hatch', mode='build', key='H'},
        {label='Floor grate', mode='build', key='G'},
        {label='Cage', mode='build', key='j'},
        {label='Restraint', mode='build', key='v'},
        {label='Lever', mode='build', key='Tl'},
        {label='Archery target', mode='build', key='A'},
        {label='Traction bench', mode='build', key='R'},
        {label='Nest box', mode='build', key='N'},
        {label='Support', mode='build', key='S'},
    }},
    {id='construct', label='Construct', tools={
        {label='Wall', mode='build', key='Cw'},
        {label='Floor', mode='build', key='Cf'},
        {label='Ramp', mode='build', key='Cr'},
        {label='Up/down stair', mode='build', key='Cx'},
        {label='Up stair', mode='build', key='Cu'},
        {label='Down stair', mode='build', key='Cd'},
        {label='Fortification', mode='build', key='CF'},
        {label='Paved road', mode='build', key='o'},
        {label='Dirt road', mode='build', key='O'},
        {label='Farm plot', mode='build', key='p'},
    }},
    {id='stockpile', label='Stockpiles', tools={
        {label='Food', mode='place', key='f'},
        {label='Stone', mode='place', key='s'},
        {label='Wood', mode='place', key='w'},
        {label='Furniture', mode='place', key='u'},
        {label='Bars/blocks', mode='place', key='b'},
        {label='Finished goods', mode='place', key='g'},
        {label='Cloth', mode='place', key='h'},
        {label='Leather', mode='place', key='l'},
        {label='Gems', mode='place', key='e'},
        {label='Weapons', mode='place', key='p'},
        {label='Armor', mode='place', key='d'},
        {label='Ammo', mode='place', key='z'},
        {label='Refuse', mode='place', key='r'},
        {label='Corpses', mode='place', key='y'},
        {label='Animals', mode='place', key='a'},
        {label='Coins', mode='place', key='n'},
        {label='Sheets', mode='place', key='S'},
    }},
    {id='zone', label='Zones', tools={
        {label='Meeting area', mode='zone', key='m'},
        {label='Bedroom', mode='zone', key='b'},
        {label='Dormitory', mode='zone', key='D'},
        {label='Dining hall', mode='zone', key='h'},
        {label='Office', mode='zone', key='o'},
        {label='Barracks', mode='zone', key='B'},
        {label='Archery range', mode='zone', key='a'},
        {label='Pen/pasture', mode='zone', key='n'},
        {label='Pit/pond', mode='zone', key='p'},
        {label='Water source', mode='zone', key='w'},
        {label='Fishing', mode='zone', key='f'},
        {label='Gather fruit', mode='zone', key='g'},
        {label='Sand', mode='zone', key='s'},
        {label='Clay', mode='zone', key='c'},
        {label='Garbage dump', mode='zone', key='d'},
        {label='Dungeon', mode='zone', key='j'},
        {label='Tomb', mode='zone', key='T'},
        {label='Animal training', mode='zone', key='t'},
    }},
    {id='remove', label='Remove', tools={
        {label='Deconstruct buildings', mode='remove', kinds={workshop=true, furniture=true, farm=true,
            road=true, bridge=true, construction=true}},
        {label='Remove stockpiles', mode='remove', kinds={stockpile=true}},
        {label='Remove zones', mode='remove', kinds={zone=true}},
    }},
}

-- normalize a drag (a -> b) into a rectangle; fixed-size tools use a
-- footprint centered on b
function tool_rect(tool, a, b)
    if tool.size then
        local w, h = tool.size.w, tool.size.h
        local x1, y1 = b.x - (w - 1) // 2, b.y - (h - 1) // 2
        return {x1=x1, y1=y1, x2=x1 + w - 1, y2=y1 + h - 1, z=b.z}
    end
    a = a or b
    return {
        x1=math.min(a.x, b.x), y1=math.min(a.y, b.y),
        x2=math.max(a.x, b.x), y2=math.max(a.y, b.y), z=b.z,
    }
end

-- quickfort sparse grid: {[z_offset] = {[row] = {[col] = text}}}
function make_grid(tool, rect, priority)
    local text = tool.key
    if tool.mode == 'dig' and priority then text = text .. tostring(priority) end
    if tool.size then
        -- single cell at the footprint center; quickfort centers the building
        local cx = rect.x1 + (tool.size.w - 1) // 2
        local cy = rect.y1 + (tool.size.h - 1) // 2
        return {[0]={[cy]={[cx]=text}}}, {x=0, y=0, z=rect.z}
    end
    local rows = {}
    for y = rect.y1, rect.y2 do
        local row = {}
        for x = rect.x1, rect.x2 do row[x] = text end
        rows[y] = row
    end
    return {[0]=rows}, {x=0, y=0, z=rect.z}
end

local function summarize(stats)
    local parts = {}
    for _, stat in pairs(stats or {}) do
        if type(stat) == 'table' and stat.label and (stat.value or 0) > 0 then
            parts[#parts + 1] = ('%s: %d'):format(stat.label, stat.value)
        end
    end
    table.sort(parts)
    return table.concat(parts, ', ')
end

-- ctx: {quickfort = module with apply_blueprint, world = adapter, priority}
function apply(tool, rect, ctx)
    if tool.mode == 'remove' then
        local n = ctx.world.remove_buildings(rect, tool.kinds)
        return ('Removed %d'):format(n)
    end
    local data, pos = make_grid(tool, rect, ctx.priority)
    local stats = ctx.quickfort.apply_blueprint{mode=tool.mode, data=data, pos=pos}
    local s = summarize(stats)
    return s ~= '' and s or 'Nothing changed'
end
