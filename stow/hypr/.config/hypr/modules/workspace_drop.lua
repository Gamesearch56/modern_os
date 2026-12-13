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
local float_keep = require("modules.float_keep")

local runtime = os.getenv("XDG_RUNTIME_DIR")
if not runtime or runtime == "" then
    runtime = "/tmp"
end
local chips_path = runtime .. "/modern-workspace-chips"
local drop_path = runtime .. "/modern-workspace-drop"
local log_path = runtime .. "/modern-workspace-drop.log"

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
local finishing = false

local function log(msg)
    local f = io.open(log_path, "a")
    if not f then
        return
    end
    if f:seek("end") > 262144 then
        f:close()
        os.rename(log_path, log_path .. ".1")
        f = io.open(log_path, "a")
        if not f then
            return
        end
    end
    f:write(os.date("%H:%M:%S "), tostring(msg), "\n")
    f:close()
end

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
    -- "current" in the chip file means active on that screen. The other
    -- monitor's active workspace is still a real drop target. Skip only
    -- the workspace the window already lives on.
    local home = drag and tonumber(drag.home) or 0
    local best = nil
    for _, c in ipairs(read_chips()) do
        if c.id > 0 and c.id ~= home and p.x >= c.x - HIT_PAD and p.y >= c.y - HIT_PAD
            and p.x < c.x + c.w + HIT_PAD and p.y < c.y + c.h + HIT_PAD then
            best = c
        end
    end
    return best
end

-- The 7th field names the monitor whose auto-hidden bar should slide in
-- because a dragged window is near its edge ("-": none).
local function write_hover(hit, reveal)
    local tail = (reveal and reveal ~= "") and reveal or "-"
    local line = "0 0 0 0 0 0 " .. tail .. "\n"
    if hit then
        line = string.format("%d %d %d %d %d %d %s\n", hit.id, hit.add and 1 or 0,
            math.floor(hit.x), math.floor(hit.y), math.floor(hit.w), math.floor(hit.h), tail)
    end
    if line == last_line then
        return
    end
    -- Replace in place. A rename gives the file a new inode, and the
    -- shell's watcher stays on the old one, so the badge never appears
    -- again until the UI is reloaded.
    local f = io.open(drop_path, "w")
    if not f then
        return
    end
    f:write(line)
    f:close()
    last_line = line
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

local function monitor_box(mon)
    if not mon then
        return nil
    end
    local ok, box = pcall(function()
        local x = tonumber(mon.x) or 0
        local y = tonumber(mon.y) or 0
        local w = tonumber(mon.width) or tonumber(mon.w) or 0
        local h = tonumber(mon.height) or tonumber(mon.h) or 0
        if w < 1 or h < 1 then
            return nil
        end
        return { x = x, y = y, w = w, h = h }
    end)
    if ok then
        return box
    end
    return nil
end

-- An auto-hidden bar cannot see a drag (Hyprland holds the pointer), so
-- it would stay away and its workspace chips could not take the window.
-- Near the bar's edge of the monitor under the pointer, name that
-- monitor; the shell slides its bar in. The band is the bar's height
-- plus its gaps, in layout (logical) pixels.
local function bar_reveal(p)
    if not drag or not drag.win or not drag.moved or not drag.bar_auto or not p then
        return ""
    end
    local raw = hl.get_monitors and hl.get_monitors()
    if type(raw) ~= "table" then
        return ""
    end
    for _, m in pairs(raw) do
        local ok, name = pcall(function()
            local scale = tonumber(m.scale) or 1
            if scale <= 0 then
                scale = 1
            end
            local w = (tonumber(m.width) or 0) / scale
            local h = (tonumber(m.height) or 0) / scale
            local t = tonumber(m.transform) or 0
            if t % 2 == 1 then
                w, h = h, w
            end
            local x = tonumber(m.x) or 0
            local y = tonumber(m.y) or 0
            if p.x < x or p.y < y or p.x >= x + w or p.y >= y + h then
                return nil
            end
            local band = drag.bar_band
            local pos = drag.bar_pos
            local near = (pos == "top" and p.y < y + band) or (pos == "bottom" and p.y >= y + h - band)
                or (pos == "left" and p.x < x + band) or (pos == "right" and p.x >= x + w - band)
            return near and tostring(m.name or "") or ""
        end)
        if ok and name ~= nil then
            return name
        end
    end
    return ""
end

local function hide(d)
    if d.hidden or not d.win then
        return
    end
    local size = win_size(d.win)
    if size then
        d.w, d.h = size.w, size.h
    end
    -- Do not float/unfloat here: floatWindow ends an active mouse drag.
    -- SUPER+drag already floated a tiled window; remember that for drop.
    if d.was_tiled then
        d.did_float = true
    end
    resize(d.win, 1, 1)
    d.hidden = true
end

-- Leaving a drop chip (including the current workspace) must not unfloat.
-- Unfloating ends the grab and tiles the window on whatever monitor the
-- pointer crossed — often workspace 1 on the other screen.
local function unhide(d)
    if not d or not d.hidden or not d.win then
        return
    end
    if d.w and d.h then
        resize(d.win, d.w, d.h)
    end
    d.hidden = false
end

-- After release only. tile_fresh: joining an occupied workspace splits
-- in half. Otherwise restore the saved size and unfloat if we floated.
-- center: a floating window landed on another workspace.
local function restore(d, tile_fresh, center)
    if not d or not d.win then
        return
    end
    if d.hidden then
        unhide(d)
    end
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
        elseif center and d.target and d.home and d.target ~= d.home then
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
        -- Let go off a chip: a floating window past the edge comes back in.
        if d and d.win then
            float_keep.keep_later(d.win)
        end
        return
    end
    local src = (d.home and d.home > 0) and d.home or ws_of(d.win)
    local follow = windows_on(src) <= 1
    local occupied = windows_on(d.target) >= 1
    local back = (not follow and hl.get_active_window) and hl.get_active_window() or nil
    local tiled = occupied and d.was_tiled
    -- dragEnd has already run. Keep the window floating until it is on
    -- the drop target so the tile opens at half, not the saved full size.
    if d.was_tiled then
        float_set(d.win, true)
        d.did_float = true
        if not d.hidden then
            d.hidden = true
            resize(d.win, 1, 1)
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
        restore(d, occupied and d.was_tiled, true)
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

local function aim(p)
    if not drag or not p then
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
                -- Prefer the press-time flag; Hyprland may already have floated.
                if drag.was_tiled == nil then
                    drag.was_tiled = true
                end
                local ok, mon = pcall(function()
                    return w.monitor
                end)
                drag.mon = ok and monitor_box(mon) or nil
            end
        end
    end
    local hit = hit_chip(p)
    local id = hit and hit.id or 0
    local reveal = bar_reveal(p)
    if reveal ~= drag.reveal then
        drag.reveal = reveal
        write_hover(hit, reveal)
    end
    if id ~= drag.target then
        drag.target = id
        write_hover(hit, reveal)
        log(string.format("hover id=%s cursor=%d,%d chips=%d home=%s",
            tostring(id), math.floor(p.x), math.floor(p.y), #read_chips(), tostring(drag.home)))
    end
end

local function step()
    scheduled = false
    if not drag then
        return
    end
    -- Do not resize or move here. Either call ends the Super+drag, and a
    -- Lua error in that call used to leave the gesture stuck until reload.
    aim(cursor())
end

local function pump()
    if not drag or scheduled or not hl.timer then
        return
    end
    scheduled = true
    hl.timer(function()
        -- A single bad tick must not clear the hover; keep polling until release.
        pcall(step)
        if drag then
            pump()
        end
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
    local mon = nil
    if win then
        local ok, m = pcall(function()
            return win.monitor
        end)
        mon = ok and monitor_box(m) or nil
    end
    drag = {
        x0 = p.x,
        y0 = p.y,
        moved = false,
        target = 0,
        hidden = false,
        win = win,
        home = win and ws_of(win) or 0,
        mon = mon,
        was_tiled = win and not is_floating(win) or false,
        reveal = "",
        bar_auto = config.value("bar.autoHide", false) == true,
        bar_pos = tostring(config.value("bar.position", "top")),
        -- BarLayout.strip: (20 + 2 * padding) scaled by height / 36.
        bar_band = math.floor((tonumber(config.value("bar.height", 38)) or 38) / 36
            * (20 + 2 * (tonumber(config.value("bar.padding", 8)) or 8)) + 0.5)
            + 2 * (tonumber(config.value("bar.edgeGap", 8)) or 8),
    }
    pump()
end

if hl.timer and hl.bind and hl.get_cursor_pos then

    local press
    local release
    local function bind_side()
        if config.value("input.mouseSideButtons", true) == false or not hl.bind then
            return
        end
        hl.bind(SIDE_DRAG, press, { non_consuming = true })
        hl.bind(SIDE_DRAG, release, { release = true, non_consuming = true })
        log("side binds restored")
    end

    press = function()
        -- A missed release leaves the gesture armed, and the next press
        -- would ignore the chip under the cursor.
        local stuck = drag ~= nil
        if drag then
            finish(false)
        end
        arm()
        local p = cursor()
        log(string.format("press stuck=%s armed=%s cursor=%s home=%s",
            tostring(stuck), tostring(drag ~= nil),
            p and (math.floor(p.x) .. "," .. math.floor(p.y)) or "nil",
            drag and tostring(drag.home) or "-"))
    end
    release = function()
        if finishing or not drag then
            log("release ignored finishing=" .. tostring(finishing) .. " drag=" .. tostring(drag ~= nil))
            return
        end
        finishing = true
        -- The timer only samples every few dozen milliseconds. The cursor
        -- at release is the drop, including when that timer never fired.
        local ok, err = pcall(function()
            aim(cursor())
            local drop_it = drag and drag.moved and drag.target > 0 and drag.target ~= drag.home
            local p = cursor()
            log(string.format("release drop=%s moved=%s target=%s home=%s cursor=%s chips=%d",
                tostring(drop_it), tostring(drag and drag.moved),
                tostring(drag and drag.target), tostring(drag and drag.home),
                p and (math.floor(p.x) .. "," .. math.floor(p.y)) or "nil",
                #read_chips()))
            finish(drop_it)
        end)
        finishing = false
        if not ok then
            log("release error " .. tostring(err))
            if drag then
                drag = nil
                write_hover(nil)
            end
        end
    end
    hl.bind(SUPER_DRAG, press, { non_consuming = true })
    hl.bind(SUPER_DRAG, release, { release = true, non_consuming = true })
    bind_side()
    log("drop binds installed")
    return { rebind_side = bind_side }
end
