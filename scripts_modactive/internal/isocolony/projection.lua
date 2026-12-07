--@ module = true
-- Isometric (2:1 dimetric) camera math. Pure Lua; no DF access.
--
-- View axes: u grows toward screen bottom-right, v toward screen bottom-left.
-- With rot == 0, map +x (east) is u and map +y (south) is v, so north-west
-- is at the top of the screen. Each rotation step turns the world 90 degrees.

-- tile widths in texture pixels; UI cells are 8x12 texture pixels
ZOOM_TILE_WIDTHS = {16, 32, 48, 64}

function new_camera(x, y, z)
    return {x=x + 0.5, y=y + 0.5, z=z, rot=0, zoom=2}
end

-- tile width, tile (diamond) height, and pixel height of one z-level
function tile_dims(cam)
    local tw = ZOOM_TILE_WIDTHS[cam.zoom]
    return tw, tw // 2, tw // 2
end

function rotate(dx, dy, rot)
    rot = rot % 4
    if rot == 0 then return dx, dy
    elseif rot == 1 then return -dy, dx
    elseif rot == 2 then return -dx, -dy
    else return dy, -dx end
end

function unrotate(u, v, rot)
    return rotate(u, v, (4 - rot % 4) % 4)
end

-- screen pixel (sx, sy) of the floor-center of map tile (x, y, z)
function project(cam, sw, sh, x, y, z)
    local tw, th, zh = tile_dims(cam)
    local u, v = rotate(x + 0.5 - cam.x, y + 0.5 - cam.y, cam.rot)
    return sw / 2 + (u - v) * tw / 2,
           sh / 2 + (u + v) * th / 2 - (z - cam.z) * zh
end

-- map tile under screen pixel (px, py), assuming the floor plane of level z
function unproject(cam, sw, sh, px, py, z)
    local tw, th, zh = tile_dims(cam)
    local a = (px - sw / 2) / (tw / 2)
    local b = (py - sh / 2 + (z - cam.z) * zh) / (th / 2)
    local dx, dy = unrotate((a + b) / 2, (b - a) / 2, cam.rot)
    return math.floor(cam.x + dx), math.floor(cam.y + dy)
end

-- painter's-algorithm key: larger is drawn later (closer to the viewer)
function depth(cam, x, y, z)
    local u, v = rotate(x, y, cam.rot)
    return u + v + z
end

-- map-space bounding box of tiles that can appear on screen when levels
-- zmin..cam.z are drawn
function visible_bounds(cam, sw, sh, zmin)
    local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
    for _, z in ipairs{cam.z, zmin} do
        for _, c in ipairs{{0, 0}, {sw, 0}, {0, sh}, {sw, sh}} do
            local x, y = unproject(cam, sw, sh, c[1], c[2], z)
            x1, y1 = math.min(x1, x), math.min(y1, y)
            x2, y2 = math.max(x2, x), math.max(y2, y)
        end
    end
    return x1 - 2, y1 - 2, x2 + 2, y2 + 2
end

-- pan along screen directions; mx/my are in tiles (+x right, +y down)
function pan(cam, mx, my)
    local dx, dy = unrotate(mx + my, my - mx, cam.rot)
    cam.x, cam.y = cam.x + dx, cam.y + dy
end

function clamp(cam, xmax, ymax, zmax)
    cam.x = math.max(0, math.min(xmax, cam.x))
    cam.y = math.max(0, math.min(ymax, cam.y))
    cam.z = math.max(0, math.min(zmax - 1, cam.z))
end

function set_zoom(cam, zoom)
    cam.zoom = math.max(1, math.min(#ZOOM_TILE_WIDTHS, zoom))
end
