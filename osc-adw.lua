-- GNOME Showtime inspired OSC for mpv
-- Install as ~/.config/mpv/scripts/osc-adw.lua and disable mpv's stock OSC.
local mp = require "mp"
local assdraw = require "mp.assdraw"
local utils = require "mp.utils"

mp.set_property_native("osc", false)
mp.set_property_native("title-bar", false)

local overlay = mp.create_osd_overlay("ass-events")
local visible = true
local popup = nil -- "menu", "settings" or "volume" while that popover is open
local submenu = nil -- "language" or "subtitles" while that settings submenu is open
local idle = false -- mpv is idle without a file, e.g. --player-operation-mode=pseudo-gui
local pressed = nil -- hitbox name under the held left mouse button
local hide_timer
local last_tap = nil
local hitboxes = {}

local C = {
    white = "&HFFFFFF&", panel = "&H3A3636&", track = "&H99FFFFFF&",
    shadow = "&H000000&", selected = "&H4E4A4A&",
    window = "&H262222&", accent = "&HE48435&", -- Adwaita dark window_bg_color, blue accent_bg_color
}

-- Layout metrics, in GTK logical pixels (100% scaling).  Every element is placed relative to a window edge, the
-- window center, or the widget it belongs to, so each value is stated once.
local L = {
    edge = 24,              -- header button centers, inset from the corners
    header_spacing = 40,    -- between adjacent header buttons
    margin = 36,            -- left/right inset of the bottom bar
    seek_y = 77,            -- seek bar, measured up from the window bottom
    time_below = 18,        -- time labels' top edge, below the seek bar
    toolbar_above = 33,     -- title/toolbar row center, above the seek bar
    toolbar_inset = 43,     -- trailing toolbar button center, from the right edge
    toolbar_spacing = 37,
    transport_lift = 29,    -- transport row center, above the window center
    transport_spacing = 58,
    button = {radius = 16, size = 16, gap = 3},
    font = {title = 21, time = 14},
    slider = {track = 3, knob = 10, hit = 12},
    popover = {
        margin = 20, gap = 3, arrow = 9, arrow_half = 8, pad = 6, radius = 11,
        min_width = 120,    -- popover.menu > contents
        -- libadwaita popover > contents: a 1px RGB(0 0 0 / 14%) border and
        -- box-shadow 0 1px 5px 1px 9%, 0 2px 14px 3px 5%.  libass \blur has
        -- sigma 0.6*blur while CSS has sigma blur/2, hence blur*0.83.
        border = 1, border_alpha = 219,
        shadows = {
            {y = 1, blur = 5*0.83, spread = 1, alpha = 232},
            {y = 2, blur = 14*0.83, spread = 3, alpha = 242},
        },
    },
    row = {h = 32, radius = 7, inset = 11, sep = 13, heading = 35, heading_inset = 14, font = 18, icon = 14, gap = 8,
        radio = 18, bullet = 8, radio_alpha = 179},  -- menu radio: 14px + 1px padding + 1px 30% border
    pill = {w = 70, h = 34, gap = 3, pad = 10, margin = 11},
    -- The idle page: a headerbar with an icon, text and an Open… button centered below it.
    header = {h = 47, font = 18, controls_radius = 11, controls_alpha = 230},
    idle_page = {
        icon = 128, icon_alpha = 115, spacing = 36, title_spacing = 12,
        title = 32, title_h = 32, description = 18, description_h = 22,
        button_h = 44, button_pad = 32,
    },
}

-- ASS drawings transcribed from the 16x16 Adwaita symbolic SVG path data.
-- Keeping them in script makes the OSC independent of the installed icon theme.
local icon = {
    play = "m 2 3 b 2 1 3 1 4 2 l 14 7 b 15 8 15 9 14 9 l 4 15 b 3 15 2 15 2 13",
    pause = "m 3 1 b 2 1 2 2 2 3 l 2 14 b 2 15 3 15 4 15 l 6 15 b 7 15 7 14 7 13 l 7 2 b 7 1 6 1 5 1 m 10 1 b 9 1 9 2 9 3 l 9 14 b 9 15 10 15 11 15 l 13 15 b 14 15 14 14 14 13 l 14 2 b 14 1 13 1 12 1",
    menu = "m 1 2 l 15 2 15 4 1 4 m 1 7 l 15 7 15 9 1 9 m 1 12 l 15 12 15 14 1 14",
    close = "m 4 4 l 5 4 8 7 11 4 12 4 12 5 9 8 12 11 12 12 11 12 8 9 5 12 4 12 4 11 7 8 4 5",
    fullscreen = "m 1 9 b 0.449 9 0 9.449 0 10 l 0 16 6 16 b 6.551 16 7 15.551 7 15 b 7 14.449 6.551 14 6 14 l 3.414 14 6.707 10.707 b 7.098 10.316 7.098 9.684 6.707 9.293 b 6.52 9.105 6.266 9 6 9 b 5.734 9 5.48 9.105 5.293 9.293 l 2 12.586 2 10 b 2 9.449 1.551 9 1 9 m 15 7 b 15.551 7 16 6.551 16 6 l 16 0 10 0 b 9.449 0 9 0.449 9 1 b 9 1.551 9.449 2 10 2 l 12.586 2 9.293 5.293 b 8.902 5.684 8.902 6.316 9.293 6.707 b 9.48 6.895 9.734 7 10 7 b 10.266 7 10.52 6.895 10.707 6.707 l 14 3.414 14 6 b 14 6.551 14.449 7 15 7",
    restore = "m 2 8 b 1.449 8 1 8.449 1 9 b 1 9.551 1.449 10 2 10 l 4.586 10 1.293 13.293 b 0.902 13.684 0.902 14.316 1.293 14.707 b 1.684 15.098 2.316 15.098 2.707 14.707 l 6 11.414 6 14 b 6 14.551 6.449 15 7 15 b 7.551 15 8 14.551 8 14 l 8 8 2 8 m 14 8 b 14.551 8 15 7.551 15 7 b 15 6.449 14.551 6 14 6 l 11.414 6 14.707 2.707 b 15.098 2.316 15.098 1.684 14.707 1.293 b 14.316 0.902 13.684 0.902 13.293 1.293 l 10 4.586 10 2 b 10 1.449 9.551 1 9 1 b 8.449 1 8 1.449 8 2 l 8 8 14 8",
    volume = "m 0 6 b 0 5 1 5 2 5 l 3 5 7 1 7 15 3 11 2 11 b 1 11 0 10 0 9 m 9 5 b 10 4 11 5 12 6 b 13 8 13 10 11 12 l 9 11 b 11 9 11 7 9 5 m 13 2 b 17 5 17 11 13 14 l 12 12 b 15 10 15 6 12 4",
    muted = "m 0 6 b 0 5 1 5 2 5 l 3 5 7 1 7 15 3 11 2 11 b 1 11 0 10 0 9 m 10 5 l 12 7 14 5 15 6 13 8 15 10 14 11 12 9 10 11 9 10 11 8 9 6",
    gear = "m 7.5 1.02 b 6.949 1.02 6.504 1.465 6.504 2.016 l 6.504 2.469 b 6.031 2.598 5.574 2.789 5.148 3.035 l 4.824 2.711 b 4.434 2.32 3.805 2.32 3.414 2.711 l 2.711 3.418 b 2.32 3.809 2.32 4.438 2.711 4.828 l 3.031 5.148 b 2.785 5.574 2.598 6.031 2.469 6.504 l 2.016 6.504 b 1.465 6.504 1.02 6.949 1.02 7.5 l 1.02 8.5 b 1.02 9.051 1.465 9.496 2.016 9.496 l 2.465 9.496 b 2.598 9.969 2.785 10.426 3.031 10.852 l 2.711 11.172 b 2.32 11.563 2.32 12.191 2.711 12.582 l 3.414 13.289 b 3.805 13.68 4.434 13.68 4.824 13.289 l 5.145 12.969 b 5.574 13.211 6.027 13.402 6.504 13.527 l 6.504 13.984 b 6.504 14.535 6.949 14.98 7.5 14.98 l 8.496 14.98 b 9.051 14.98 9.496 14.535 9.496 13.984 l 9.496 13.531 b 9.969 13.402 10.426 13.211 10.852 12.965 l 11.172 13.289 b 11.563 13.68 12.191 13.68 12.582 13.289 l 13.289 12.582 b 13.68 12.191 13.68 11.563 13.289 11.172 l 12.969 10.852 b 13.211 10.426 13.402 9.969 13.527 9.496 l 13.981 9.496 b 14.535 9.496 14.981 9.051 14.981 8.5 l 14.981 7.5 b 14.981 6.949 14.535 6.504 13.981 6.504 l 13.531 6.504 b 13.402 6.031 13.211 5.574 12.965 5.148 l 13.289 4.828 b 13.68 4.438 13.68 3.809 13.289 3.418 l 12.582 2.711 b 12.191 2.32 11.563 2.32 11.172 2.711 l 10.852 3.031 b 10.426 2.789 9.969 2.602 9.496 2.473 l 9.496 2.016 b 9.496 1.465 9.051 1.02 8.496 1.02 l 7.5 1.02 m 8.016 4.996 b 9.676 4.996 11.016 6.34 11.016 7.996 b 11.016 9.652 9.676 10.996 8.016 10.996 b 6.359 10.996 5.016 9.652 5.016 7.996 b 5.016 6.34 6.359 4.996 8.016 4.996",
    rewind = "m 8.254 1 b 8.121 1.008 7.988 1.047 7.879 1.117 l 4.129 3.367 b 3.918 3.508 3.793 3.75 3.801 4 b 3.801 4.25 3.914 4.5 4.129 4.637 l 7.879 6.887 b 7.988 6.957 8.121 6.996 8.254 7 l 9.004 7 9.004 5 b 10.75 4.996 12.297 6.133 12.82 7.801 b 13.344 9.465 12.731 11.281 11.297 12.281 b 11 12.484 10.836 12.828 10.867 13.188 b 10.898 13.547 11.117 13.859 11.441 14.012 b 11.77 14.164 12.152 14.125 12.445 13.918 b 14.586 12.414 15.512 9.695 14.727 7.199 b 13.938 4.699 11.621 3.004 9.004 3 l 9.004 1 8.254 1 m 7.16 8.898 b 5.625 8.898 4.594 10.148 4.594 12.02 b 4.594 13.859 5.609 15.086 7.117 15.086 b 8.641 15.086 9.672 13.84 9.672 11.957 b 9.672 10.121 8.656 8.898 7.16 8.898 m 2.285 8.988 l 0.215 10.184 0.777 11.258 1.68 10.789 1.68 13.719 0.52 13.719 0.52 15.004 4.246 15.004 4.246 13.719 3.18 13.719 3.18 8.988 2.285 8.988 m 7.125 10.184 b 7.723 10.184 8.129 10.918 8.129 12.027 b 8.129 13.094 7.73 13.805 7.152 13.805 b 6.535 13.801 6.137 13.066 6.137 11.969 b 6.137 10.895 6.535 10.184 7.125 10.184",
    forward = "m 7.004 1 l 7.004 3 b 4.383 3.004 2.07 4.699 1.281 7.199 b 0.496 9.695 1.418 12.414 3.563 13.918 b 3.855 14.125 4.234 14.164 4.563 14.012 b 4.887 13.859 5.109 13.547 5.137 13.188 b 5.168 12.828 5.004 12.484 4.707 12.281 b 3.277 11.281 2.66 9.465 3.188 7.801 b 3.707 6.133 5.254 4.996 7.004 5 l 7.004 7 7.754 7 b 7.887 6.996 8.016 6.953 8.129 6.883 l 11.879 4.633 b 12.086 4.492 12.211 4.254 12.207 4 b 12.211 3.746 12.086 3.508 11.879 3.367 l 8.129 1.117 b 8.016 1.047 7.887 1.004 7.754 1 l 7.004 1 m 13.16 8.898 b 11.625 8.898 10.594 10.148 10.594 12.02 b 10.594 13.856 11.606 15.086 13.113 15.086 b 14.641 15.086 15.672 13.84 15.672 11.957 b 15.672 10.121 14.656 8.898 13.16 8.898 m 8.285 8.984 l 6.215 10.18 6.777 11.254 7.68 10.785 7.68 13.719 6.52 13.719 6.52 15 10.246 15 10.246 13.719 9.18 13.719 9.18 8.984 8.285 8.984 m 13.125 10.18 b 13.723 10.18 14.129 10.918 14.129 12.027 b 14.129 13.094 13.731 13.805 13.148 13.805 b 12.535 13.805 12.137 13.066 12.137 11.965 b 12.137 10.891 12.535 10.18 13.125 10.18",
    go_next = "m 4 2 b 4 1.734 4.105 1.48 4.293 1.293 b 4.684 0.902 5.316 0.902 5.707 1.293 l 11.707 7.293 b 11.895 7.48 12 7.734 12 8 b 12 8.266 11.895 8.52 11.707 8.707 l 5.707 14.707 b 5.316 15.098 4.684 15.098 4.293 14.707 b 4.105 14.52 4 14.266 4 14 b 4 13.734 4.105 13.48 4.293 13.293 l 9.586 8 4.293 2.707 b 4.105 2.52 4 2.266 4 2",
    rotate_left = "m 8.914 2 b 8.34 2.008 7.762 2.086 7.188 2.238 b 4.133 3.059 2 5.836 2 9 l 0 9 0 10 0.008 10 b 0.004 10.266 0.109 10.52 0.293 10.707 l 2.293 12.707 b 2.684 13.098 3.316 13.098 3.707 12.707 l 5.707 10.707 b 5.891 10.52 5.996 10.266 5.996 10 l 6 10 6 9 4 9 b 4 6.73 5.516 4.758 7.707 4.168 b 9.895 3.582 12.195 4.535 13.332 6.5 b 14.465 8.465 14.141 10.93 12.535 12.535 b 12.145 12.926 12.145 13.559 12.535 13.949 b 12.926 14.34 13.559 14.34 13.949 13.949 b 16.188 11.711 16.645 8.238 15.063 5.5 b 13.875 3.445 11.758 2.176 9.484 2.02 b 9.293 2.004 9.105 1.996 8.914 2",
    rotate_right = "m 7.086 2 b 7.66 2.008 8.238 2.086 8.813 2.238 b 11.867 3.059 14 5.836 14 9 l 16 9 16 10 15.992 10 b 15.996 10.266 15.891 10.52 15.707 10.707 l 13.707 12.707 b 13.316 13.098 12.684 13.098 12.293 12.707 l 10.293 10.707 b 10.105 10.52 10.004 10.266 10.004 10 l 10 10 10 9 12 9 b 12 6.73 10.484 4.758 8.293 4.168 b 6.105 3.582 3.805 4.535 2.668 6.5 b 1.535 8.465 1.859 10.93 3.465 12.535 b 3.855 12.926 3.855 13.559 3.465 13.949 b 3.074 14.34 2.441 14.34 2.051 13.949 b -0.188 11.711 -0.645 8.238 0.938 5.5 b 2.125 3.445 4.242 2.176 6.516 2.02 b 6.703 2.004 6.895 1.996 7.086 2",
    video = "m 0.68 4 l 0 4 0 13 0.645 13 5 8.465 m 7 3.004 b 5.355 3.004 4 4.359 4 6.004 l 4 11.004 b 4 12.648 5.355 14.004 7 14.004 l 13 14.004 b 14.645 14.004 16 12.648 16 11.004 l 16 6.004 b 16 4.359 14.645 3.004 13 3.004 m 7 5.004 l 13 5.004 b 13.57 5.004 14 5.434 14 6.004 l 14 11.004 b 14 11.574 13.57 12.004 13 12.004 l 7 12.004 b 6.43 12.004 6 11.574 6 11.004 l 6 6.004 b 6 5.434 6.43 5.004 7 5.004",
    check = "m 13.754 4.66 b 13.93 4.461 14.016 4.199 14 3.934 b 13.981 3.668 13.859 3.422 13.66 3.246 b 13.461 3.07 13.199 2.984 12.934 3 b 12.668 3.02 12.422 3.141 12.246 3.34 l 5.949 10.535 3.707 8.293 b 3.316 7.902 2.684 7.902 2.293 8.293 b 2.105 8.48 2 8.734 2 9 b 2 9.266 2.105 9.52 2.293 9.707 l 5.293 12.707 b 5.488 12.902 5.758 13.012 6.031 13 b 6.309 12.992 6.57 12.867 6.754 12.66 l 13.754 4.66",
}

local function esc(s)
    return (s or ""):gsub("\\", "\\e"):gsub("{", "\\{"):gsub("}", "\\}"):gsub("\n", " ")
end

local function fmt_time(t)
    if not t or t < 0 then return "0:00" end
    t = math.floor(t + 0.5)
    local h, m, s = math.floor(t / 3600), math.floor(t / 60) % 60, t % 60
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%d:%02d", m, s)
end

local function add_box(name, x1, y1, x2, y2, action)
    hitboxes[#hitboxes + 1] = {name=name, x1=x1, y1=y1, x2=x2, y2=y2, action=action}
end

local function shape(a, path, x, y, size, color, alpha, with_shadow)
    local scale = size / 16
    if with_shadow ~= false then
        -- Equivalent to Showtime's stacked CSS drop-shadows: one crisp edge
        -- and one broad halo for bright or low-contrast video frames.
        a:new_event()
        a:append(string.format("{\\an7\\pos(%.1f,%.1f)\\p1\\fscx%.2f\\fscy%.2f\\bord0\\shad0\\blur0.8\\1c%s\\1a&H%02X&}", x, y, scale*100, scale*100, C.shadow, 70))
        a:append(path)
        a:new_event()
        a:append(string.format("{\\an7\\pos(%.1f,%.1f)\\p1\\fscx%.2f\\fscy%.2f\\bord0\\shad0\\blur4\\1c%s\\1a&H%02X&}", x, y, scale*100, scale*100, C.shadow, 145))
        a:append(path)
    end
    a:new_event()
    a:append(string.format("{\\an7\\pos(%.1f,%.1f)\\p1\\fscx%.2f\\fscy%.2f\\bord0\\shad0\\1c%s\\1a&H%02X&}", x, y, scale*100, scale*100, color or C.white, alpha or 0))
    a:append(path)
end

local function text(a, value, x, y, size, align, bold, alpha)
    a:new_event()
    a:append(string.format("{\\an%d\\pos(%.1f,%.1f)\\fnAdwaita Sans\\fs%d\\b%d\\bord0\\shad0\\1c%s\\1a&H%02X&}%s", align or 7, x, y, size, type(bold)=="number" and bold or (bold and 1 or 0), C.white, alpha or 0, esc(value)))
end

-- Width of a text() label, measured by libass on a hidden overlay drawn at the
-- same resolution as the OSC.  Falls back to an estimate where mpv can't
-- compute bounds.
local measure_overlay = mp.create_osd_overlay("ass-events")
measure_overlay.hidden, measure_overlay.compute_bounds = true, true
local text_widths = {}
local function text_width(value, size, bold, res_x, res_y)
    local key = size..(bold and "b" or "r")..value
    if not text_widths[key] then
        measure_overlay.res_x, measure_overlay.res_y = res_x, res_y
        measure_overlay.data = string.format("{\\an7\\pos(0,0)\\fnAdwaita Sans\\fs%d\\b%d\\bord0\\shad0}%s", size, bold and 1 or 0, esc(value))
        local r = measure_overlay:update()
        if r and r.x0 and r.x1 then
            text_widths[key] = r.x1 - r.x0
        else
            local _, chars = value:gsub("[^\128-\191]", "")
            return chars * size * 0.5
        end
    end
    return text_widths[key]
end

local function shadow_text(a, value, x, y, size, align, bold)
    for _,layer in ipairs({{0.8,65},{4,145}}) do
        a:new_event()
        a:append(string.format("{\\an%d\\pos(%.1f,%.1f)\\fnAdwaita Sans\\fs%d\\b%d\\bord0\\shad0\\blur%g\\1c%s\\1a&H%02X&}%s", align or 7,x,y,size,bold and 1 or 0,layer[1],C.shadow,layer[2],esc(value)))
    end
    text(a,value,x,y,size,align,bold)
end

local function rect(a, x1, y1, x2, y2, color, alpha)
    a:new_event()
    a:append(string.format("{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H%02X&}m %.1f %.1f l %.1f %.1f %.1f %.1f %.1f %.1f", color, alpha or 0, x1,y1,x2,y1,x2,y2,x1,y2))
end

local function round_rect(a, x1, y1, x2, y2, r, color, alpha)
    r = math.min(r, (x2-x1)/2, (y2-y1)/2)
    local k = r * 0.55228475
    a:new_event()
    a:append(string.format("{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H%02X&}", color, alpha or 0))
    a:append(string.format("m %.1f %.1f l %.1f %.1f b %.1f %.1f %.1f %.1f %.1f %.1f l %.1f %.1f b %.1f %.1f %.1f %.1f %.1f %.1f l %.1f %.1f b %.1f %.1f %.1f %.1f %.1f %.1f l %.1f %.1f b %.1f %.1f %.1f %.1f %.1f %.1f",
        x1+r,y1,x2-r,y1,x2-r+k,y1,x2,y1+r-k,x2,y1+r,x2,y2-r,x2,y2-r+k,x2-r+k,y2,x2-r,y2,x1+r,y2,x1+r-k,y2,x1,y2-r+k,x1,y2-r,x1,y1+r,x1,y1+r-k,x1+r-k,y1,x1+r,y1))
end

local function circle(a,cx,cy,r,color,alpha,blur)
    local k=r*0.55228475
    a:new_event()
    a:append(string.format("{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\blur%g\\1c%s\\1a&H%02X&}",blur or 0,color,alpha or 0))
    a:append(string.format("m %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f",
        cx,cy-r,cx+k,cy-r,cx+r,cy-k,cx+r,cy,cx+r,cy+k,cx+k,cy+r,cx,cy+r,cx-k,cy+r,cx-r,cy+k,cx-r,cy,cx-r,cy-k,cx-k,cy-r,cx,cy-r))
end

local function shadow_circle(a,cx,cy,r)
    circle(a,cx,cy,r,C.shadow,70,0.8)
    circle(a,cx,cy,r,C.shadow,145,4)
    circle(a,cx,cy,r,C.white,0,0)
end

-- The overlay is drawn in logical pixels (see L) rather than physical ones:
-- its resolution is the OSD size divided by the display scale, and libass
-- scales every position, font, border and blur to fit.
local function ui_scale()
    return mp.get_property_number("display-hidpi-scale",1)
end

local function osd_size()
    local w,h=mp.get_osd_size()
    local k=ui_scale()
    return math.floor(w/k+0.5),math.floor(h/k+0.5)
end

-- An annulus: the outer circle clockwise and the inner one counter-clockwise,
-- so the hole stays empty under both fill rules.
local function ring(a,cx,cy,r,width,color,alpha)
    -- dir 1 traces the circle clockwise (top, right, bottom, left), -1 mirrors it.
    local function arc(r,dir)
        local k,s=r*0.55228475,r*dir
        return string.format(" m %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f",
            cx,cy-r, cx+k*dir,cy-r, cx+s,cy-k, cx+s,cy, cx+s,cy+k, cx+k*dir,cy+r, cx,cy+r,
            cx-k*dir,cy+r, cx-s,cy+k, cx-s,cy, cx-s,cy-k, cx-k*dir,cy-r, cx,cy-r)
    end
    a:new_event()
    a:append(string.format("{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H%02X&}",color,alpha or 0))
    a:append(arc(r,1)..arc(r-width,-1))
end

local function mouse()
    local x, y = mp.get_mouse_pos()
    if not x then return -1,-1 end
    local w,h=mp.get_osd_size()
    if w<1 or h<1 then return -1,-1 end
    local uw,uh=osd_size()
    return x*uw/w, y*uh/h
end

local function is_hovered(x1,y1,x2,y2)
    local x,y=mouse()
    return x>=x1 and x<=x2 and y>=y1 and y<=y2
end


-- A popover outline: rounded rect x1,y1,x2,y2 with an optional arrow merged
-- into its top or bottom edge, so fill, border and shadow all follow it.
-- arrow = {x=center, tip=y of the point, half=half base width}.  The outline
-- is grown outward by o.grow (borders, CSS shadow spread), moved down by
-- o.dy (shadow offset) and blurred by o.blur.
local function popover_shape(a,x1,y1,x2,y2,r,arrow,color,alpha,o)
    local g,dy=o and o.grow or 0,o and o.dy or 0
    x1,y1,x2,y2,r=x1-g,y1-g+dy,x2+g,y2+g+dy,r+g
    local k=r*0.55228475
    local top,bottom="",""
    if arrow then
        local ax=math.max(x1+r+arrow.half,math.min(arrow.x,x2-r-arrow.half))
        local half=arrow.half+g
        if arrow.tip<y1 then
            top=string.format(" l %.2f %.2f %.2f %.2f %.2f %.2f",ax-half,y1,ax,arrow.tip-g+dy,ax+half,y1)
        else
            bottom=string.format(" l %.2f %.2f %.2f %.2f %.2f %.2f",ax+half,y2,ax,arrow.tip+g+dy,ax-half,y2)
        end
    end
    a:new_event()
    a:append(string.format("{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\blur%.2f\\1c%s\\1a&H%02X&}",o and o.blur or 0,color,alpha))
    a:append(string.format("m %.2f %.2f",x1+r,y1)..top)
    a:append(string.format(" l %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f l %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f",
        x2-r,y1,x2-r+k,y1,x2,y1+r-k,x2,y1+r,x2,y2-r,x2,y2-r+k,x2-r+k,y2,x2-r,y2)..bottom)
    a:append(string.format(" l %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f l %.2f %.2f b %.2f %.2f %.2f %.2f %.2f %.2f",
        x1+r,y2,x1+r-k,y2,x1,y2-r+k,x1,y2-r,x1,y1+r,x1,y1+r-k,x1+r-k,y1,x1+r,y1))
end

local function blurred_rect(a,x1,y1,x2,y2,alpha,blur)
    a:new_event()
    a:append(string.format("{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\blur%.1f\\1c%s\\1a&H%02X&}m %.1f %.1f l %.1f %.1f %.1f %.1f %.1f %.1f",
        blur,C.shadow,alpha,x1,y1,x2,y1,x2,y2,x1,y2))
end

local function shade(a,w,h)
    -- ASS has no gradient fill.  A light full-frame veil plus oversized,
    -- blurred edge shapes produces a continuous falloff without striping.
    rect(a,0,0,w,h,C.shadow,230)
    blurred_rect(a,-56,-72,w+56,h*.055,174,42)
    blurred_rect(a,-64,h*.82,w+64,h+72,185,50)
    blurred_rect(a,-64,h*.94,w+64,h+80,155,30)
end

-- Circular icon button centered on (o.x, o.y).  Returns o so popovers and
-- neighbouring widgets can be positioned from it.  Like Showtime, the icon
-- (not the hover background) shrinks while the button is held.
local function icon_button(a,o)
    o.radius=o.radius or L.button.radius
    local r,hr,size=o.radius,o.hit_radius or o.radius+2,o.size or L.button.size
    if pressed==o.name then size=size*0.8 end
    if is_hovered(o.x-hr,o.y-hr,o.x+hr,o.y+hr) then
        round_rect(a,o.x-r,o.y-r,o.x+r,o.y+r,r,C.white,217)
    end
    shape(a,o.icon,o.x-size/2,o.y-size/2,size,C.white,0,o.shadow)
    add_box(o.name,o.x-hr,o.y-hr,o.x+hr,o.y+hr,o.action)
    return o
end

-- Rectangular hit area with a rounded highlight while hovered or selected.
local function highlight_box(a,name,x1,y1,x2,y2,radius,action,selected)
    if selected or is_hovered(x1,y1,x2,y2) then round_rect(a,x1,y1,x2,y2,radius,C.selected,0) end
    add_box(name,x1,y1,x2,y2,action)
end

local function slider_knob(a,x,y) shadow_circle(a,x,y,L.slider.knob) end

-- Horizontal slider; o.action receives the clicked position as a 0..1 fraction.
local function slider(a,o)
    local fx=o.x1+(o.x2-o.x1)*o.value
    local t,hit=L.slider.track/2,L.slider.hit
    rect(a,o.x1,o.y-t,o.x2,o.y+t,C.track,o.track_alpha)
    rect(a,o.x1,o.y-t,fx,o.y+t,C.white,0)
    o.knob(a,fx,o.y)
    add_box(o.name,o.x1,o.y-hit,o.x2,o.y+hit,function(mx) o.action((mx-o.x1)/(o.x2-o.x1)) end)
end

-- Popover rows: {h=height, w=minimum width (optional), draw=fn(a,x1,y1,x2,y2)}.
-- popover() stacks them top to bottom and sizes itself around them.
local function separator()
    return {h=L.row.sep, draw=function(a,x1,y1,x2)
        local y=y1+L.row.sep/2
        rect(a,x1+2,y-0.5,x2-2,y+0.5,C.white,210)
    end}
end

local function heading(label)
    return {h=L.row.heading, draw=function(a,x1,y1,x2,y2)
        text(a,label,x1+L.row.heading_inset,(y1+y2)/2,L.row.font,4,true)
    end}
end

local function menu_item(label,accel,action)
    return {h=L.row.h, draw=function(a,x1,y1,x2,y2)
        local cy=(y1+y2)/2
        highlight_box(a,label,x1,y1,x2,y2,L.row.radius,action)
        text(a,label,x1+L.row.inset,cy,L.row.font,4,false)
        if accel then text(a,accel,x2-L.row.inset,cy,L.row.font,6,false,90) end
    end}
end

-- Settings rows reserve a leading column for a check mark or, when o.radio is
-- true or false, a radio indicator.  o.trailing, if given, draws right-aligned
-- content ending at the x coordinate it is passed.  o.submenu names the
-- submenu the row opens on hover or click (row.anchor is then set to the row's
-- top-left corner while it is open); hovering any other row closes it unless
-- o.nested marks the row as part of the submenu itself; o.width is the label's width,
-- which lets the row report the width it needs.
local function settings_item(label,o)
    local size,R=L.row.icon,L.row
    local opens=o.submenu and function() submenu=o.submenu end or o.action
    local row={h=R.h, w=o.width and 2*R.inset+size+R.gap+o.width}
    row.draw=function(a,x1,y1,x2,y2)
        local cy,left,right=(y1+y2)/2,x1+R.inset,x2-R.inset
        if opens then
            if not o.nested and is_hovered(x1,y1,x2,y2) then submenu=o.submenu end
            local open=o.submenu and submenu==o.submenu
            if open then row.anchor={x=x1,y=y1} end
            highlight_box(a,label,x1,y1,x2,y2,R.radius,opens,open)
        end
        if o.checked then shape(a,icon.check,left,cy-size/2,size,C.white,0,false) end
        if o.radio~=nil then
            local cx=left+size/2
            ring(a,cx,cy,R.radio/2,1,C.white,R.radio_alpha)
            if o.radio then circle(a,cx,cy,R.bullet/2,C.white,0) end
        end
        text(a,label,left+size+R.gap,cy,R.font,4,false)
        if o.chevron then shape(a,icon.go_next,right-size,cy-size/2,size,C.white,170,false) end
        if o.trailing then o.trailing(a,right,cy) end
    end
    return row
end

-- A centered row of pill toggles, one per value; the current one stays lit.
local function pill_group(name,values,current,format,action)
    local P=L.pill
    local total=#values*(P.w+P.gap)-P.gap
    return {h=P.h+P.margin, w=total+2*P.pad, draw=function(a,x1,y1,x2,y2)
        local cy,x=(y1+y2)/2,(x1+x2-total)/2
        for i,v in ipairs(values) do
            highlight_box(a,name..i,x,cy-P.h/2,x+P.w,cy+P.h/2,P.h/2,function() action(v) end,v==current)
            text(a,format(v),x+P.w/2,cy,L.row.font,5,true)
            x=x+P.w+P.gap
        end
    end}
end

-- A panel whose arrow points at anchor (an icon_button), opening on the given
-- side.  It is centered on the anchor where it fits and clamped to the window;
-- when clamping vertically pulls it off the anchor, the arrow is dropped.
local function measure_rows(rows,width)
    local P=L.popover
    local height=2*P.pad
    for _,r in ipairs(rows) do
        height=height+r.h
        if r.w then width=math.max(width,r.w+2*P.pad) end
    end
    return width,height
end

-- The popover body: border, shadows and fill, then the rows.  The whole
-- panel is a hitbox so clicks on its padding don't dismiss it.
local function panel(a,x1,y1,width,height,rows,arrow)
    local P=L.popover
    local x2,y2=x1+width,y1+height
    for _,s in ipairs(P.shadows) do
        popover_shape(a,x1,y1,x2,y2,P.radius,arrow,C.shadow,s.alpha,{grow=P.border+s.spread,dy=s.y,blur=s.blur})
    end
    popover_shape(a,x1,y1,x2,y2,P.radius,arrow,C.shadow,P.border_alpha,{grow=P.border})
    popover_shape(a,x1,y1,x2,y2,P.radius,arrow,C.panel,0)
    add_box("panel",x1,y1,x2,y2,function() end)
    local y=y1+P.pad
    for _,r in ipairs(rows) do r.draw(a,x1+P.pad,y,x2-P.pad,y+r.h); y=y+r.h end
end

local function popover(a,w,h,anchor,side,width,rows)
    local P=L.popover
    local width,height=measure_rows(rows,width)
    local px=math.max(P.margin,math.min(anchor.x-width/2,w-P.margin-width))
    local tip,py
    if side=="below" then
        tip=anchor.y+anchor.radius+P.gap; py=tip+P.arrow
    else
        tip=anchor.y-anchor.radius-P.gap; py=tip-P.arrow-height
    end
    local clamped=math.max(P.margin,math.min(py,h-P.margin-height))
    local arrow=clamped==py and {x=anchor.x,tip=tip,half=P.arrow_half} or nil
    panel(a,px,clamped,width,height,rows,arrow)
end

-- A submenu opened from a popover row (anchor = the row's top-left corner).
-- Like GtkPopoverMenu's, it sits to the row's left with its top edge level
-- with the row, and has no arrow.
local function submenu_popover(a,w,h,anchor,rows)
    local P=L.popover
    local width,height=measure_rows(rows,P.min_width)
    local x1=math.max(P.margin,anchor.x-P.gap-width)
    local y1=math.max(P.margin,math.min(anchor.y,h-P.margin-height))
    panel(a,x1,y1,width,height,rows)
end

local function toggle_popup(name)
    popup=popup~=name and name or nil
    submenu=nil
end

local function schedule_hide()
    visible = true
    if hide_timer then hide_timer:kill() end
    hide_timer = mp.add_timeout(3, function()
        if not popup and not idle then
            visible = false
            hitboxes = {}
            overlay:remove()
        end
    end)
end

-- Runs the platform's file chooser and passes the chosen path to callback.
local function choose_file(title,filter,exts,callback)
    popup,submenu=nil,nil
    local args
    local is_windows = package.config:sub(1,1) == '\\'
    if is_windows then
        args = {"powershell", "-NoProfile", "-Command", "Add-Type -AssemblyName System.Windows.Forms; $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Title = '"..title.."'; $d.Filter = '"..filter.."|*."..table.concat(exts,";*.").."|All Files|*.*'; if($d.ShowDialog() -eq 'OK') { $d.FileName }"}
    elseif os.execute("command -v zenity >/dev/null") then
        args = {"zenity", "--file-selection", "--title="..title, "--file-filter="..filter.." | *."..table.concat(exts," *."), "--file-filter=All files | *"}
    elseif os.execute("command -v kdialog >/dev/null") then
        args = {"kdialog", "--title", title, "--getopenfilename", ".", filter.." (*."..table.concat(exts," *.")..");;All Files (*.*)"}
    elseif os.execute("command -v osascript >/dev/null") then
        args = {"osascript", "-e", 'POSIX path of (choose file of type {"'..table.concat(exts,'", "')..'"})'}
    else
        mp.osd_message("No file chooser found", 3)
        return
    end
    mp.command_native_async({name="subprocess", playback_only=false, capture_stdout=true, args=args},
        function(success, result)
            if success and result and result.status == 0 then
                local path = (result.stdout or ""):gsub("[\r\n]+$", "")
                if path ~= "" then callback(path) end
            end
            schedule_hide()
        end)
end

local function open_file()
    choose_file("Open File","Videos",{"mp4","mkv","webm","avi","mov","m4v"},
        function(path) mp.commandv("loadfile", path, "replace") end)
end

local function add_subtitle_file()
    choose_file("Add Subtitle File","Subtitles",{"srt","ass","ssa","vtt","sub","sup"},
        function(path) mp.commandv("sub-add", path, "select") end)
end

-- Menu actions.  Those without an mpv command of their own are exposed as
-- script bindings, so they can be rebound in input.conf like any other
-- command; the menu shows whichever key is currently bound to each.
local function binding(name,fn)
    mp.add_key_binding(nil,name,fn)
    return {cmd="script-binding "..mp.get_script_name().."/"..name, fn=fn}
end

local function command(cmd)
    return {cmd=cmd, fn=function() mp.command(cmd) end}
end

local menu_entries = {
    {"New Window", binding("new-window",function() mp.commandv("run","mpv","--player-operation-mode=pseudo-gui") end)},
    {"Open…", binding("open-file",open_file)},
    "separator",
    {"Show in Files", binding("show-in-files",function() local path=mp.get_property("path"); if path then local dir=select(1,utils.split_path(path)); mp.commandv("run","xdg-open",dir) end end)},
    "separator",
    {"Take Screenshot", command("screenshot")},
    "separator",
    {"Keyboard Shortcuts", command("script-binding stats/display-page-4-toggle")},
    {"About Video Player", binding("about",function() mp.osd_message("mpv-osc-adw",3) end)},
}

-- Map each command to the key that triggers it.  input-bindings lists user
-- bindings after the defaults they override, so later entries win, both for
-- a command bound to several keys and for a key bound in several places
-- (where the highest priority wins; negative priority means inactive).
local function bound_keys()
    local bindings=mp.get_property_native("input-bindings",{})
    local active,keys={},{}
    for _,b in ipairs(bindings) do
        if b.priority>=0 and (not active[b.key] or b.priority>=active[b.key].priority) then active[b.key]=b end
    end
    for _,b in ipairs(bindings) do
        local cmd=(b.cmd or ""):gsub("%s+"," "):match("^ ?(.-) ?$")
        if active[b.key]==b then keys[cmd]=b.key end
    end
    return keys
end

local function menu_popover(a,w,h,menu_button)
    local keys,rows=bound_keys(),{}
    for _,e in ipairs(menu_entries) do
        rows[#rows+1]=e=="separator" and separator() or menu_item(e[1],keys[e[2].cmd],e[2].fn)
    end
    popover(a,w,h,menu_button,"below",236,rows)
end

-- The idle page: icon, title, description and an "Open…" pill button,
-- stacked and centered in the area below the headerbar.
local function idle_page(a,w,h)
    local S=L.idle_page
    local block=S.icon+S.spacing+S.title_h+S.title_spacing+S.description_h+S.spacing+S.button_h
    local cx,y=w/2,(L.header.h+h-block)/2
    shape(a,icon.video,cx-S.icon/2,y,S.icon,C.white,S.icon_alpha,false)
    y=y+S.icon+S.spacing
    text(a,"Watch Videos",cx,y+S.title_h/2,S.title,5,800)
    y=y+S.title_h+S.title_spacing
    text(a,"Drag and drop videos here",cx,y+S.description_h/2,S.description,5,false)
    y=y+S.description_h+S.spacing
    local label="Open…"
    local bw=text_width(label,S.description,true,w,h)+2*S.button_pad
    local x1,x2=cx-bw/2,cx+bw/2
    round_rect(a,x1,y,x2,y+S.button_h,S.button_h/2,C.accent,0)
    -- Adwaita lightens a hovered button by 10% of its foreground color.
    if is_hovered(x1,y,x2,y+S.button_h) then round_rect(a,x1,y,x2,y+S.button_h,S.button_h/2,C.white,230) end
    add_box("open",x1,y,x2,y+S.button_h,open_file)
    text(a,label,cx,y+S.button_h/2,S.description,5,true)
end

local function render()
    local w, h = osd_size()
    hitboxes = {}
    if w < 1 or h < 1 or not visible then overlay:remove(); return end
    local a = assdraw.ass_new()

    if idle then
        -- The idle page: a flat headerbar over the window
        -- background, with the window controls' usual circle behind close.
        rect(a,0,0,w,h,C.window,0)
        text(a,"Video Player",w/2,L.header.h/2,L.header.font,5,true)
        circle(a,w-L.edge,L.edge,L.header.controls_radius,C.white,L.header.controls_alpha)
    else
        -- Showtime's .shade: a quiet edge gradient that keeps white controls
        -- legible over bright video without dimming the middle of the picture.
        shade(a,w,h)
    end

    -- Header controls, anchored to the top corners.
    local close_x=w-L.edge
    if not idle then
        icon_button(a,{name="fullscreen",x=L.edge,y=L.edge,
            icon=mp.get_property_native("fullscreen") and icon.restore or icon.fullscreen,
            action=function() mp.command("cycle fullscreen") end})
    end
    local menu_button=icon_button(a,{name="menu",x=close_x-L.header_spacing,y=L.edge,shadow=not idle,
        icon=icon.menu,action=function() toggle_popup("menu") end})
    icon_button(a,{name="close",x=close_x,y=L.edge,radius=12,hit_radius=L.button.radius+2,shadow=not idle,
        icon=icon.close,action=function() mp.command("quit") end})

    if idle then
        idle_page(a,w,h)
        if popup=="menu" then menu_popover(a,w,h,menu_button) else popup=nil end
        overlay.res_x, overlay.res_y, overlay.data = w,h,a.text
        overlay:update()
        return
    end

    -- Central transport controls.
    local cx,cy=w/2,h/2-L.transport_lift
    icon_button(a,{name="rewind",x=cx-L.transport_spacing,y=cy,radius=25,size=19,
        icon=icon.rewind,
        action=function() mp.commandv("seek",-10,"relative+exact") end})
    icon_button(a,{name="pause",x=cx,y=cy,radius=34,size=30,
        icon=mp.get_property_native("pause") and icon.play or icon.pause,
        action=function() mp.command("cycle pause") end})
    icon_button(a,{name="forward",x=cx+L.transport_spacing,y=cy,radius=25,size=19,
        icon=icon.forward,
        action=function() mp.commandv("seek",10,"relative+exact") end})

    -- Bottom bar: title and trailing buttons share one middle-aligned toolbar
    -- row above the seek bar; the time labels sit below its two ends.
    local duration = mp.get_property_number("duration", 0)
    local pos = mp.get_property_number("time-pos", 0)
    local title = mp.get_property("media-title", "Video"):gsub("%.[^%.]+$", "")
    local seek_y=h-L.seek_y
    local toolbar_y,time_y=seek_y-L.toolbar_above,seek_y+L.time_below
    shadow_text(a,title,L.margin,toolbar_y,L.font.title,4,true)
    slider(a,{name="seek",x1=L.margin,x2=w-L.margin,y=seek_y,track_alpha=217,
        value=duration>0 and math.max(0,math.min(1,pos/duration)) or 0,
        knob=slider_knob,
        action=function(f) if duration>0 then mp.commandv("seek",duration*f,"absolute+exact") end end})
    shadow_text(a,fmt_time(pos),L.margin,time_y,L.font.time,7,true)
    shadow_text(a,fmt_time(duration),w-L.margin,time_y,L.font.time,9,true)
    local settings_x=w-L.toolbar_inset
    local volume_button=icon_button(a,{name="volume",x=settings_x-L.toolbar_spacing,y=toolbar_y,
        icon=mp.get_property_native("mute") and icon.muted or icon.volume,
        action=function() toggle_popup("volume") end})
    local settings_button=icon_button(a,{name="settings",x=settings_x,y=toolbar_y,
        icon=icon.gear,action=function() toggle_popup("settings") end})

    if popup=="menu" then
        menu_popover(a,w,h,menu_button)
    elseif popup=="settings" then
        local repeat_on=mp.get_property("loop-file","no")=="inf"
        local language=settings_item("Language",{chevron=true,submenu="language"})
        local subtitles=settings_item("Subtitles",{chevron=true,submenu="subtitles"})
        -- Width comes from the speed pills, the widest row.
        popover(a,w,h,settings_button,"above",0,{
            language,
            subtitles,
            separator(),
            settings_item("Repeat",{checked=repeat_on,action=function()
                mp.set_property("loop-file",repeat_on and "no" or "inf")
            end}),
            separator(),
            settings_item("Rotate",{trailing=function(a,right,cy)
                local r=L.button.radius
                icon_button(a,{name="rotate-left",x=right-3*r-L.button.gap,y=cy,radius=r,size=L.row.icon,shadow=false,
                    icon=icon.rotate_left,
                    action=function() mp.commandv("add","video-rotate",-90) end})
                icon_button(a,{name="rotate-right",x=right-r,y=cy,radius=r,size=L.row.icon,shadow=false,
                    icon=icon.rotate_right,
                    action=function() mp.commandv("add","video-rotate",90) end})
            end}),
            separator(),
            heading("Playback Speed"),
            pill_group("speed",{0.5,1,1.25,1.5,2},mp.get_property_number("speed",1),
                function(s) return (string.format("%g",s):gsub("^%d+$","%0.0")).."×" end,
                function(s) mp.set_property_number("speed",s) end),
        })
        if submenu then
            local function item(label,o)
                o.width,o.nested=text_width(label,L.row.font,false,w,h),true
                return settings_item(label,o)
            end
            local function tracks(kind,prop,rows)
                for _,t in ipairs(mp.get_property_native("track-list",{})) do
                    if t.type==kind then
                        rows[#rows+1]=item(t.title or t.lang or ("Track "..t.id),{radio=t.selected,
                            action=function() mp.set_property_number(prop,t.id) end})
                    end
                end
                return rows
            end
            if submenu=="language" and language.anchor then
                local rows=tracks("audio","aid",{})
                if #rows>0 then submenu_popover(a,w,h,language.anchor,rows) end
            elseif submenu=="subtitles" and subtitles.anchor then
                local rows={item("None",{radio=mp.get_property("sid","no")=="no",
                    action=function() mp.set_property("sid","no") end})}
                tracks("sub","sid",rows)
                rows[#rows+1]=item("Add Subtitle File…",{action=add_subtitle_file})
                submenu_popover(a,w,h,subtitles.anchor,rows)
            end
        end
    elseif popup=="volume" then
        popover(a,w,h,volume_button,"above",200,{{h=50,draw=function(a,x1,y1,x2,y2)
            local cy=(y1+y2)/2
            local mute=icon_button(a,{name="mute",x=x1+L.slider.knob+L.row.inset,y=cy,shadow=false,
                icon=mp.get_property_native("mute") and icon.muted or icon.volume,
                action=function() mp.command("cycle mute") end})
            local vol=math.min(100,mp.get_property_number("volume",100))
            slider(a,{name="volslider",x1=mute.x+mute.radius+L.row.inset,x2=x2-L.row.inset-L.slider.knob/2,y=cy,track_alpha=217,
                value=vol/100,
                knob=slider_knob,
                action=function(f) mp.set_property_number("volume",100*f) end})
        end}})
    end
    overlay.res_x, overlay.res_y, overlay.data = w,h,a.text
    overlay:update()
end

local function box_at(x,y)
    for i=#hitboxes,1,-1 do local b=hitboxes[i]; if x>=b.x1 and x<=b.x2 and y>=b.y1 and y<=b.y2 then return b end end
end

local function activate(x,y)
    local b=box_at(x,y)
    if b then b.action(x,y); schedule_hide(); render(); return true end
    if popup then
        popup,submenu=nil,nil
        schedule_hide()
        render()
        return true
    end
    return false
end

local function video_tap(x,y)
    local w = osd_size()
    local zone = x < w/3 and "left" or (x > w*2/3 and "right" or "center")
    local now = mp.get_time()
    if last_tap and last_tap.zone == zone and now-last_tap.time <= 0.32 then
        if zone=="left" then mp.commandv("seek",-10,"relative+exact") elseif zone=="right" then mp.commandv("seek",10,"relative+exact") else mp.command("cycle fullscreen") end
        last_tap=nil; schedule_hide(); render(); return
    end
    last_tap={zone=zone,time=now}
end

-- Actions fire on button down; the release only ends the pressed look.
mp.add_forced_key_binding("MBTN_LEFT","adw-click",function(e)
    if e.event=="up" then
        if pressed then pressed=nil; render() end
    elseif e.event=="down" or e.event=="press" then
        local x,y=mouse()
        local b=e.event=="down" and box_at(x,y)
        pressed=b and b.name or nil
        if not activate(x,y) then video_tap(x,y) end
    end
end,{complex=true})
mp.add_forced_key_binding("MOUSE_MOVE","adw-move",function() schedule_hide(); render() end)
mp.add_forced_key_binding("MBTN_LEFT_DBL","adw-native-double",function() end) -- suppress mpv's default fullscreen binding
mp.add_forced_key_binding("WHEEL_UP","adw-vol-up",function() mp.commandv("add","volume",5); popup="volume"; schedule_hide(); render() end)
mp.add_forced_key_binding("WHEEL_DOWN","adw-vol-down",function() mp.commandv("add","volume",-5); popup="volume"; schedule_hide(); render() end)

for _,p in ipairs({"pause","time-pos","duration","media-title","osd-dimensions","fullscreen","volume","mute","speed","loop-file","display-hidpi-scale"}) do mp.observe_property(p,"native",function() if visible then render() end end) end
mp.register_event("file-loaded",function() schedule_hide(); render() end)
mp.register_event("end-file",function() visible=true; render() end)
mp.observe_property("idle-active","bool",function(_,v)
    idle=v
    if idle then popup,submenu=nil,nil end
    schedule_hide(); render()
end)
mp.register_event("shutdown",function() overlay:remove() end)
schedule_hide(); render()
