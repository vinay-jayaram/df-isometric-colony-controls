-- Full isometric fortress-mode interface with Timberborn-style controls.
--@ module = true

--[====[
isocolony
=========
Toggles the isometric colony interface. Usage::

    isocolony          toggle the interface (fortress mode only)
    isocolony show     open it
    isocolony hide     close it

While the mod is active in a fortress, Ctrl-I toggles the interface.
]====]

local ui = reqscript('internal/isocolony/ui')

local GLOBAL_KEY = 'isocolony'
local KEYBINDING = 'Ctrl-I@dwarfmode'

local function add_keybinding()
    dfhack.run_command_silent('keybinding', 'add', KEYBINDING, 'isocolony')
end

dfhack.onStateChange[GLOBAL_KEY] = function(sc)
    if sc == SC_MAP_UNLOADED then
        ui.hide()
        dfhack.run_command_silent('keybinding', 'clear', KEYBINDING, 'isocolony')
        -- don't stay registered in worlds where this mod isn't active
        dfhack.onStateChange[GLOBAL_KEY] = nil
    elseif sc == SC_MAP_LOADED and dfhack.world.isFortressMode() then
        add_keybinding()
    end
end

if dfhack.isMapLoaded() and dfhack.world.isFortressMode() then
    add_keybinding()
end

if dfhack_flags.module then return end

local function show()
    if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
        qerror('isocolony needs a loaded fortress')
    end
    ui.show()
end

local cmd = ({...})[1]
if cmd == 'show' then show()
elseif cmd == 'hide' then ui.hide()
elseif cmd == nil or cmd == 'toggle' then
    if ui.is_shown() then ui.hide() else show() end
else
    print(dfhack.script_help())
end
