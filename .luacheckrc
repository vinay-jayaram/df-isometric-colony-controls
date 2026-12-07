std = 'lua53'
max_line_length = 120
-- DFHack script modules export their API as globals
allow_defined_top = true
globals = {'df', 'dfhack'}
-- 131: module exports are globals; 212: unused self/args in callbacks
ignore = {'131', '212'}
read_globals = {
    'reqscript', 'require', 'defclass', 'xyz2pos', 'qerror',
    'dfhack_flags', 'copyall',
    'SC_MAP_LOADED', 'SC_MAP_UNLOADED',
    'COLOR_BLACK', 'COLOR_WHITE', 'COLOR_GREY', 'COLOR_DARKGREY', 'COLOR_YELLOW',
    'COLOR_LIGHTCYAN',
}
files['tests/'] = {globals = {'reqscript'}}
