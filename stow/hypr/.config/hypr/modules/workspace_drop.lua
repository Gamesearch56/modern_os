-- Drag a window onto a workspace chip in the bar. Hyprland grabs the
-- pointer for the whole drag, so the bar never receives the hover, and
-- this compositor has no cursor-move event. A timer runs only while the
-- drag button is held, reads the pointer, and stops on release.
-- The bar writes chip rectangles to the runtime file; this module writes
-- back the chip under the pointer.

local config = require("modules.config")
local windows = require("modules.windows")
local motion = require("modules.motion_tokens")
local workspaces = require("modules.workspaces")

local runtime = os.getenv("XDG_RUNTIME_DIR")
if not runtime or runtime == "" then
    runtime = "/tmp"
end
local chips_path = runtime .. "/modern-workspace-chips"
local drop_path = runtime .. "/modern-workspace-drop"

-- Over a chip the window would cover the bar. Hide it; the badge names
-- the workspace. Hyprland's drag still holds the pointer.
local DRAG_THRESHOLD = 10
local HIT_PAD = 8
local TICK_MS = 32

local SUPER_DRAG = "SUPER + mouse:272"
local SIDE_DRAG = "mouse:275"

local drag = nil
local last_line = ""
local scheduled = false

local function cursor()
    local p = hl.get_cursor_pos and hl.get_cursor_pos()
    if not p then
        return nil
    end
    local x = tonumber(p.x or p[1])
    local y = tonumber(p.y or p[2])
    if not x or not y then
        return nil
    end
    return { x = x, y = y }
end

local function read_chips()
    local f = io.open(chips_path, "r")
    if not f then
        return {}
    end
    local out = {}
    for line in f:lines() do
        local id, x, y, w, h, current, add = line:match(
            "^(%-?%d+)%s+(%-?%d+)%s+(%-?%d+)%s+(%-?%d+)%s+(%-?%d+)%s+(%d)%s+(%d)%s*$")
        if id then
            out[#out + 1] = {
                id = tonumber(id),
                x = tonumber(x),
                y = tonumber(y),
                w = tonumber(w),
                h = tonumber(h),
                current = current == "1",
                add = add == "1",
            }
        end
    end
    f:close()
    return out
end

local function hit_chip(p)
    if not p then
        return nil
    end
    local best = nil
    for _, c in ipairs(read_chips()) do
        if c.id > 0 and not c.current and p.x >= c.x - HIT_PAD and p.y >= c.y - HIT_PAD
            and p.x < c.x + c.w + HIT_PAD and p.y < c.y + c.h + HIT_PAD then
            best = c
        end
    end
    return best
end

local function write_hover(hit)
    local line = "0 0 0 0 0 0\n"
    if hit then
        line = string.format("%d %d %d %d %d %d\n", hit.id, hit.add and 1 or 0,
            math.floor(hit.x), math.floor(hit.y), math.floor(hit.w), math.floor(hit.h))
    end
    if line == last_line then
        return
    end
    last_line = line
    local tmp = drop_path .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then
        return
    end
    f:write(line)
    f:close()
    os.rename(tmp, drop_path)
end

local function window_title(w)
    local ok, title = pcall(function()
        return tostring(w.title or w.initialTitle or w.initial_title or "")
    end)
    return ok and title or ""
end

-- The bar and the shell's own applications share a class. A titled
-- application (Settings, Files, …) can be moved; chrome cannot.
local function shell_window(w)
    local ok, cls = pcall(function()
        return string.lower(tostring(w.class or ""))
    end)
    if not ok or cls:find("quickshell", 1, true) == nil then
        return false
    end
    return not windows.app_title(window_title(w))
end

-- HL.Workspace is userdata. A table check misses .id, tonumber(ws) is
-- nil, and every window looks absent. The drop then restores the old
-- full size into the new split, which clamps the other window to a strip.
local function ws_of(w)
    local ok, id = pcall(function()
        local ws = w.workspace
        if type(ws) == "number" then
            return ws
        end
        if ws == nil then
            return 0
        end
        return tonumber(ws.id) or 0
    end)
    if not ok or not id or id <= 0 then
        return 0
    end
    return id
end

local function shown(w)
    if shell_window(w) then
        return false
    end
    local ok, mapped = pcall(function() return w.mapped end)
    if ok and mapped == false then
        return false
    end
    return ws_of(w) > 0
end

local function windows_on(id)
    local list = hl.get_windows and hl.get_windows() or {}
    if type(list) ~= "table" then
        return 0
    end
    local n = 0
    for _, w in pairs(list) do
        if type(w) == "table" and shown(w) and ws_of(w) == id then
            n = n + 1
        end
    end
    return n
end

local function win_size(w)
    local ok, got = pcall(function()
        local s = w.size
        if type(s) ~= "table" then
            return nil
        end
        local x = tonumber(s.x or s[1]) or 0
        local y = tonumber(s.y or s[2]) or 0
        if x < 1 or y < 1 then
            return nil
        end
        return { w = x, h = y }
    end)
    if ok then
        return got
    end
    return nil
end

local function is_floating(w)
    local ok, f = pcall(function() return w.floating end)
    return ok and (f == true or f == 1)
end

local function is_fullscreen(w)
    local ok, f = pcall(function() return tonumber(w.fullscreen) or 0 end)
    return ok and f >= 1
end

local function resize(w, x, y)
    if not (hl.dsp and hl.dsp.window and hl.dsp.window.resize) then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.window.resize({
            x = math.floor(x),
            y = math.floor(y),
            relative = false,
            window = w,
        }))
    end)
end

local function float_set(w, on)
    if not (hl.dsp and hl.dsp.window and hl.dsp.window.float) then
        return
    end
    -- "set" and "unset" are not actions. They fall through to a toggle,
    -- so a window Hyprland had already floated was tiled again and then
    -- resized down to the drag preview.
    pcall(function()
        hl.dispatch(hl.dsp.window.float({
            action = on and "enable" or "disable",
            window = w,
        }))
    end)
end

local function center_win(w)
    if not (hl.dsp and hl.dsp.window and hl.dsp.window.center) then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.window.center({ window = w }))
    end)
end

local function focus_win(w)
    if not (hl.dsp and hl.dsp.focus) then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.focus({ window = w }))
    end)
end

-- default_split_ratio 1 is half of the tile. A window that was tiled
-- before the drag comes back at its old size and crowds the others out.
local function split_even()
    if not (hl.dsp and hl.dsp.layout) then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.layout("splitratio 1 exact"))
    end)
end

local function later(fn, ms)
    if not hl.timer then
        pcall(fn)
        return
    end
    local timeout = tonumber(ms) or 64
    if timeout < 1 then
        timeout = 1
    end
    hl.timer(function()
        pcall(fn)
    end, { timeout = timeout, type = "oneshot" })
end

-- The workspace slide is what closes the empty source. Split after it,
-- or the dropped window is given its old full size at the end.
local function slide_ms()
    local scale = tonumber(config.value("motion.scale", 1)) or 1
    if scale < 0 then
        scale = 0
    end
    local base = motion.durationLongMs or 400
    local ms = math.floor(base * scale) + 80
    if ms < 80 then
        ms = 80
    end
    return ms
end

local function focus_ws(id)
    if not (hl.dsp and hl.dsp.focus) or not id or id <= 0 then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.focus({ workspace = id }))
    end)
end

local function toggle_fullscreen(w)
    if not (hl.dsp and hl.dsp.window and hl.dsp.window.fullscreen) then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.window.fullscreen({ window = w }))
    end)
end

local function set_opacity(w, value)
    if not (w and hl.dsp and hl.dsp.window and hl.dsp.window.set_prop) then
        return
    end
    local v = tostring(value)
    pcall(function()
        hl.dispatch(hl.dsp.window.set_prop({ prop = "opacity", value = v, window = w }))
    end)
    pcall(function()
        hl.dispatch(hl.dsp.window.set_prop({
            prop = "opacity_inactive",
            value = v,
            window = w,
        }))
    end)
end

-- The drag can park the invisible window on the other monitor's
-- workspace. Pull it back without following the view.
local function hold_home(d)
    if not (d and d.win and d.home and d.home > 0 and d.hidden) then
        return
    end
    if ws_of(d.win) ~= d.home then
        workspaces.transfer(d.win, d.home, 400)
    end
end

local function hide(d)
    if d.hidden or not d.win then
        return
    end
    local size = win_size(d.win)
    if size then
        d.w, d.h = size.w, size.h
    end
    d.fullscreen = is_fullscreen(d.win)
    if d.fullscreen then
        toggle_fullscreen(d.win)
    end
    -- SUPER+drag already floats a tiled window. was_tiled is what matters
    -- for the drop, not the floating state under the pointer.
    if d.was_tiled or not is_floating(d.win) then
        float_set(d.win, true)
        d.did_float = true
    end
    set_opacity(d.win, 0)
    d.hidden = true
end

-- tile_fresh: the window is joining a workspace that already has one.
-- Restoring its old size would keep the whole area. Unset floating and
-- split the tile in half, the same way a newly opened window does.
-- A window that was already floating keeps floating and is centered.
local function restore(d, tile_fresh)
    if not d or not d.hidden or not d.win then
        return
    end
    set_opacity(d.win, 1)
    if d.did_float and tile_fresh then
        float_set(d.win, false)
        focus_win(d.win)
        split_even()
    else
        if d.w and d.h then
            resize(d.win, d.w, d.h)
        end
        if d.did_float then
            float_set(d.win, false)
        else
            center_win(d.win)
        end
        if d.fullscreen then
            toggle_fullscreen(d.win)
        end
    end
    d.hidden = false
    d.did_float = false
    d.fullscreen = false
end

local function finish(drop_it)
    local d = drag
    drag = nil
    write_hover(nil)
    if not (d and d.win and drop_it and d.target > 0) then
        restore(d, false)
        return
    end
    local src = (d.home and d.home > 0) and d.home or ws_of(d.win)
    local follow = windows_on(src) <= 1
    local occupied = windows_on(d.target) >= 1
    local back = (not follow and hl.get_active_window) and hl.get_active_window() or nil
    local tiled = occupied and d.was_tiled
    -- dragEnd tiles the window back on whichever workspace the pointer
    -- crossed. Keep it floating until it is on the drop target.
    if d.was_tiled then
        float_set(d.win, true)
        d.did_float = true
        if not d.hidden then
            d.hidden = true
            set_opacity(d.win, 0)
        end
    end
    later(function()
        workspaces.transfer(d.win, d.target, slide_ms() + 200)
        if follow and tiled then
            focus_ws(d.target)
            later(function()
                restore(d, true)
                later(function()
                    focus_win(d.win)
                    split_even()
                end, 80)
            end, slide_ms())
            return
        end
        restore(d, occupied and d.was_tiled)
        if not tiled then
            if follow then
                focus_ws(d.target)
            end
            return
        end
        later(function()
            focus_win(d.win)
            split_even()
            if back and back ~= d.win then
                focus_win(back)
            end
        end)
    end)
end

local function step()
    scheduled = false
    if not drag then
        return
    end
    local p = cursor()
    if not p then
        return
    end
    if not drag.moved then
        local dx = p.x - drag.x0
        local dy = p.y - drag.y0
        if dx * dx + dy * dy < DRAG_THRESHOLD * DRAG_THRESHOLD then
            return
        end
        drag.moved = true
        if not drag.win then
            local w = hl.get_active_window and hl.get_active_window()
            if w and not shell_window(w) then
                drag.win = w
                drag.home = ws_of(w)
                drag.was_tiled = not is_floating(w)
            end
        end
    end
    local hit = hit_chip(p)
    local id = hit and hit.id or 0
    if id ~= drag.target then
        drag.target = id
        write_hover(hit)
        if id > 0 then
            hide(drag)
        else
            restore(drag)
        end
    end
    if drag.hidden then
        hold_home(drag)
    end
end

local function pump()
    if not drag or scheduled or not hl.timer then
        return
    end
    scheduled = true
    hl.timer(function()
        local ok = pcall(step)
        if not ok then
            finish(false)
            return
        end
        pump()
    end, { timeout = TICK_MS, type = "oneshot" })
end

local function arm()
    if drag then
        return
    end
    local p = cursor()
    if not p then
        return
    end
    -- Capture before SUPER+drag floats the window, or the drop thinks
    -- it was always floating and restores the full size into a strip.
    local w = hl.get_active_window and hl.get_active_window()
    local win = (w and not shell_window(w)) and w or nil
    drag = {
        x0 = p.x,
        y0 = p.y,
        moved = false,
        target = 0,
        hidden = false,
        win = win,
        home = win and ws_of(win) or 0,
        was_tiled = win and not is_floating(win) or false,
    }
    pump()
end

if hl.timer and hl.bind and hl.get_cursor_pos then

    local function press()
        arm()
    end
    local function release()
        local drop_it = drag and drag.moved and drag.target > 0
        finish(drop_it)
    end
    hl.bind(SUPER_DRAG, press, { non_consuming = true })
    hl.bind(SUPER_DRAG, release, { release = true, non_consuming = true })
    if config.value("input.mouseSideButtons", true) ~= false then
        hl.bind(SIDE_DRAG, press, { non_consuming = true })
        hl.bind(SIDE_DRAG, release, { release = true, non_consuming = true })
    end
end
