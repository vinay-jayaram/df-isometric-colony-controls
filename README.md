# Isometric Colony Controls

A Dwarf Fortress (Steam) mod that lets you play fortress mode from a full
isometric interface, with controls modeled on Timberborn and Whiskerwood:
WASD panning, Q/E rotation, mouse-wheel zoom, layer slicing, and a bottom
toolbar for digging, building, stockpiles and zones.

It is a DFHack mod: a Lua screen draws the map isometrically and sends your
commands to the game through DFHack's quickfort engine, so designations,
buildings, stockpiles and zones are real game objects. You can return to the
classic UI at any time (`Ctrl-I` or `Esc`) for menus this mod doesn't cover
yet, such as labors, nobles or trade.

## Requirements

- Dwarf Fortress (Steam, v50+)
- [DFHack](https://store.steampowered.com/app/2346660/DFHack__Dwarf_Fortress_Modding_Engine/)
  for the same DF version

## Install

**Steam Workshop:** subscribe to the mod, then enable it in the mod list when
you create or load a world.

**Manual:** copy this repository (at minimum `info.txt` and
`scripts_modactive/`) into `Dwarf Fortress/mods/isometric_colony_controls/`,
then enable it in the world's mod list.

## Use

Load a fortress and press `Ctrl-I`, or run `isocolony` in the DFHack console.

| Action | Keys |
| --- | --- |
| Pan | `W` `A` `S` `D` / arrows / middle-drag (hold Shift for fast) |
| Rotate | `Q` / `E` |
| Zoom | mouse wheel, `+` / `-` |
| Layer up / down | Shift + wheel, `R` / `F`, PgUp / PgDn |
| Pause | Space |
| Game speed | `1` `2` `3` |
| Dig / Workshops / Furniture / Construct / Stockpiles / Zones / Remove | `T` `B` `N` `C` `G` `Z` `X` |
| Next / previous tool | Tab / Shift-Tab |
| Dig priority | `[` / `]` |
| Cut-away or full-height walls | `V` |
| Max levels scanned below the cut | `,` / `.` |
| Show/hide zones | Shift-`Z` |
| Open selection in classic UI | Enter |
| Cancel tool, close panel, then leave | Esc / right-click |
| Help | `?` or `H` |

Left-click a unit, building or tile to inspect it. With a tool selected,
left-drag to designate or place over an area. Fixed-size buildings like
workshops are placed centered on the cursor.

Like Timberborn and Whiskerwood, you see every level at once: hills,
valleys, cliffs and rivers are drawn at their real heights, down to whatever
is visible from the camera. Moving the layer up or down (Shift-wheel, `R`/`F`)
sets a cut level: everything above it is hidden, and walls on that level are
drawn low so you can look into rooms. Lower ground fades slightly with depth.

## Configure

Create `dfhack-config/isocolony.json` in your DF folder to override any
default from
[`config.lua`](scripts_modactive/internal/isocolony/config.lua), for example:

```json
{
  "depth": 60,
  "wall_mode": "full",
  "bindings": { "rotate_ccw": ["CUSTOM_Z"], "cat_zone": ["CUSTOM_Y"] }
}
```

Keys are DF interface key names (`CUSTOM_W`, `CONTEXT_SCROLL_UP`, ...),
optionally prefixed with `SHIFT+`, `CTRL+` or `ALT+`, or `CHAR:x` for a typed
character.

## How it works

| Module | Role |
| --- | --- |
| `projection.lua` | 2:1 isometric camera: project/unproject, rotation, pan |
| `scene.lua` | walks visible map columns top-down and builds a depth-sorted sprite list |
| `sprites.lua` | procedurally generated tile, wall, plant, unit and overlay sprites |
| `compositor.lua` | composites sprites into one texture per UI cell, cached by content |
| `world.lua` | reads tiles, units and buildings from DF through DFHack |
| `tools.lua` | toolbar tools, mapped to quickfort dig/build/place/zone keys |
| `input.lua`, `config.lua` | keybindings and settings |
| `hud.lua`, `ui.lua` | toolbar layout and the full-screen DFHack screen |

## Development

The pure modules run under stock Lua 5.3 against a mock fortress:

```sh
luacheck .
lua5.3 tests/run.lua
lua5.3 tests/render_preview.lua preview.ppm [rotation] [zoom] [z]
```

`render_preview.lua` draws the mock fortress through the real scene and
compositor, so you can check rendering changes without starting the game.

## Status

Early version. The rendering, input, toolbar and quickfort integration have
only been tested outside the game; please report anything that misbehaves
in-game. Not yet covered by this UI: labors, military, nobles, trade and
other menus (use the classic UI for those).
