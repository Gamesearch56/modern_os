-- Settings → Design → Windows → "Schwebende Fenster einrasten": a floating
-- window let go past the screen edge, or under the bar or the dock, slides
-- back inside the free area (the same gap to the edge as the tiles).
-- Hyprland ends a drag when anything moves the window during it, so this
-- only runs once the mouse button is up. A drop on a workspace chip in
-- the bar is not a "let go": workspace_drop.lua handles that one.

local config = require("modules.config")

local M = {}

local SETTLE_MS = 150

function M.enabled()
    return config.value("windows.snap", true) ~= false
end

local function num(v, fallback)
    return tonumber(v) or fallback
end

-- The free area of the window's monitor in layout pixels: the monitor
-- minus the bar and dock (reserved) and the gaps to the screen edge.
local function free_area(w)
    local m = w.monitor
    if type(m) ~= "table" and hl.get_active_monitor then
        m = hl.get_active_monitor()
    end
    if type(m) ~= "table" then
        return nil
    end
    local scale = num(m.scale, 1)
    if scale <= 0 then
        scale = 1
    end
    local mw = num(m.width, 0) / scale
    local mh = num(m.height, 0) / scale
    if num(m.transform, 0) % 2 == 1 then
        mw, mh = mh, mw
    end
    if mw < 1 or mh < 1 then
        return nil
    end
    local r = type(m.reserved) == "table" and m.reserved or {}
    local side = num(config.value("windows.gapsOut", 10), 10)
    local vert = num(config.value("windows.gapsVertical", side), side)
    local x = num(m.x, 0) + num(r.left, 0) + side
    local y = num(m.y, 0) + num(r.top, 0) + vert
    return {
        x = x,
        y = y,
        w = mw - num(r.left, 0) - num(r.right, 0) - side * 2,
        h = mh - num(r.top, 0) - num(r.bottom, 0) - vert * 2,
    }
end

local function clamp(v, lo, hi)
    if hi < lo then
        return lo
    end
    return math.max(lo, math.min(hi, v))
end

function M.keep(w)
    if not w or not M.enabled() then
        return
    end
    local floating = w.floating == true or w.floating == 1
    if not floating or num(w.fullscreen, 0) >= 1 or w.pinned == true then
        return
    end
    local at, size = w.at, w.size
    if type(at) ~= "table" or type(size) ~= "table" then
        return
    end
    local x, y = num(at.x, 0), num(at.y, 0)
    local sw, sh = num(size.x, 0), num(size.y, 0)
    -- Hidden while it travels to another workspace.
    if sw <= 2 or sh <= 2 then
        return
    end
    local a = free_area(w)
    if not a then
        return
    end
    -- Bigger than the free area: keep its top left corner inside.
    local nx = clamp(x, a.x, a.x + a.w - sw)
    local ny = clamp(y, a.y, a.y + a.h - sh)
    if math.abs(nx - x) < 1 and math.abs(ny - y) < 1 then
        return
    end
    hl.dispatch(hl.dsp.window.move({ x = math.floor(nx), y = math.floor(ny), window = w }))
end

-- After the drop has settled (workspace_drop restores the size first).
function M.keep_later(w, ms)
    if not w or not M.enabled() or not hl.timer then
        return
    end
    hl.timer(function()
        pcall(M.keep, w)
    end, { timeout = ms or SETTLE_MS, type = "oneshot" })
end

-- A window dragged by its own title bar: the left button goes up without
-- SUPER. Passes through, so clicks are untouched.
if hl.bind and hl.get_active_window then
    hl.bind("mouse:272", function()
        if not M.enabled() then
            return
        end
        local ok, w = pcall(hl.get_active_window)
        if ok and w then
            M.keep_later(w)
        end
    end, { release = true, non_consuming = true })
end

return M
