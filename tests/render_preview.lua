-- Renders the sample fortress through the real scene + compositor into a
-- PPM image, so the isometric output can be inspected without DF:
--   lua5.3 tests/render_preview.lua out.ppm [rot] [zoom] [z] [x] [y]
local H = dofile((arg[0]:match('^(.*)/[^/]+$') or '.') .. '/harness.lua')
local mock = dofile(H.root .. '/tests/mock_world.lua')
local proj = reqscript('internal/isocolony/projection')
local scene = reqscript('internal/isocolony/scene')
local compositor = reqscript('internal/isocolony/compositor')
local sprites = reqscript('internal/isocolony/sprites')

local out = arg[1] or 'preview.ppm'
local cols, rows = 160, 60
local CW, CH = 8, 12
local store = {}
local backend = {
    create=function(px) store[#store + 1] = px; return #store end,
    texpos=function(h) return h end,
}
local W = mock.sample()
local cam = proj.new_camera(tonumber(arg[5]) or 32, tonumber(arg[6]) or 32, tonumber(arg[4]) or 15)
cam.rot = tonumber(arg[2]) or 0
cam.zoom = tonumber(arg[3]) or 2
local sc = scene.new()
local items = sc:build(cam, cols * CW, rows * CH, W, {
    hover={x=20, y=24, z=5}, preview={x1=31, y1=26, x2=34, y2=28, z=5},
})
local comp = compositor.new(backend, CW, CH, {budget=1e9})
local frame = comp:build(items, cols, rows)
local bg = sprites.PALETTE.sky
local f = assert(io.open(out, 'wb'))
f:write(('P6\n%d %d\n255\n'):format(cols * CW, rows * CH))
local buf = {}
for y = 0, rows * CH - 1 do
    local r, cy = y // CH, y % CH
    for x = 0, cols * CW - 1 do
        local c, cx = x // CW, x % CW
        local h = frame.tex[r * cols + c + 1]
        if h then
            local p = store[h][cy * CW + cx + 1]
            local pr, pg, pb = sprites.unpack_rgba(p)
            buf[#buf + 1] = string.char(pr, pg, pb)
        else
            buf[#buf + 1] = string.char(bg[1], bg[2], bg[3])
        end
    end
end
f:write(table.concat(buf))
f:close()
print(('%d sprites, %d cell textures -> %s'):format(#items, #store, out))
