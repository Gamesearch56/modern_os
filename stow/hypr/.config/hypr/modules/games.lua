-- Game windows: tearing, and fullscreen when the title asks for it.
local config = require("modules.config")

local function on(path, fallback)
    local v = config.value(path, fallback)
    return v ~= false
end

local M = {}

local function dispatch_toggle()
    if hl.dispatch and hl.dsp and hl.dsp.window and hl.dsp.window.fullscreen then
        hl.dispatch(hl.dsp.window.fullscreen({ layout_aware = false }))
    end
end

-- Keybinds call this. With auto-fullscreen off it is only the toggle.
M.toggle_fullscreen = dispatch_toggle

local auto_fs = on("gaming.autoFullscreen", true)
local auto_opt = on("gaming.autoOptimize", false)
local game_mode = config.value("gaming.mode", false) == true

local game_match = require("modules.game_match")
local class, title = game_match.class, game_match.title
local excluded, is_game = game_match.excluded, game_match.is_game

local function effects(name, match)
    local rule = {
        name = name,
        match = match,
        -- Opaque RGB and a fixed buffer. A game window does not need the
        -- desktop border, radius, dim, or glow.
        force_rgbx = true,
        persistent_size = true,
        border_size = 0,
        rounding = 0,
        no_dim = true,
        no_glow = true,
    }
    if auto_opt or game_mode then
        rule.content = "game"
        rule.idle_inhibit = "fullscreen"
    end
    if auto_opt then
        rule.immediate = true
        rule.no_blur = true
        rule.no_shadow = true
        rule.no_anim = true
        rule.no_wobble = true
        rule.opaque = true
        -- Tearing and variable refresh fight on the same window. The
        -- other monitors keep their own refresh.
        rule.no_vrr = true
    end
    return rule
end

-- The game's own fullscreen request is ignored. Honoring it switches an
-- X11 window to exclusive fullscreen, the cursor is then mapped across
-- both monitors, and a later SUPER+F is undone on the next frame.
-- SUPER+F is a compositor toggle and still works. Maximize (borderless)
-- is still honored.
local function suppress_fs(name, match)
    local rule = { name = name, match = match, suppress_event = "fullscreen" }
    hl.window_rule(rule)
end

local function arm(name, match)
    hl.window_rule(effects(name, match))
    if auto_fs then
        suppress_fs(name .. "-no-client-fs", match)
    end
end

if type(class) == "string" and class ~= "" then
    arm("modern-game-class", { class = class })
    arm("modern-game-initial-class", { initial_class = class })
end
if type(title) == "string" and title ~= "" then
    arm("modern-game-title", { title = title, class = game_match.browser_class })
end
if type(game_match.xdg_tag) == "string" and game_match.xdg_tag ~= "" then
    arm("modern-game-xdg", { xdg_tag = game_match.xdg_tag })
end
if type(game_match.extra_pattern) == "string" and game_match.extra_pattern ~= "" then
    arm("modern-game-extra", { class = game_match.extra_pattern })
    arm("modern-game-extra-initial", { initial_class = game_match.extra_pattern })
end

if not auto_fs and not auto_opt and not game_mode then
    return M
end

local fs_on = true
local fs_sec = -1

local function auto_fs_on()
    local now = os.time()
    if now == fs_sec then
        return fs_on
    end
    fs_sec = now
    fs_on = config.value("gaming.autoFullscreen", true) ~= false
    return fs_on
end

local done = {}
local armed = {}
local yielded = {}
local covered = {}
local tries = {}
-- Set while a dispatch of ours is what the next fullscreen event is.
local own = {}
-- User left fullscreen (SUPER+F or the mouse). Later client requests
-- must not put the window back.
local released = {}
-- True for a short time after we force fullscreen, so a game restating
-- borderless during startup is still covered. Cleared by a timer, not
-- os.clock, which is CPU time and barely moves while idle.
local forcing = {}
local force_gen = {}
local leaving = {}

local function addr_of(w)
    if not w then
        return ""
    end
    return tostring(w.address or "")
end

-- Mode 2 covers the screen. Mode 1 is maximized: a windowed-fullscreen
-- game (GxMaximize) asks for that, and the bar stays up.
-- w.fullscreen is Hyprland's mode; fullscreen_client is the game's.
local function mode_num(v)
    local n = tonumber(v)
    if n then
        return n
    end
    if v == true then
        return 2
    end
    return 0
end

local function fs_of(w)
    if not w then
        return 0
    end
    local v = mode_num(w.fullscreen)
    if v == 0 and w.fullscreen == nil then
        v = mode_num(w.fullscreen_client)
    end
    return v
end

local function mark_force(addr)
    if addr == "" then
        return
    end
    local gen = (force_gen[addr] or 0) + 1
    force_gen[addr] = gen
    forcing[addr] = true
    own[addr] = true
    if not hl.timer then
        return
    end
    hl.timer(function()
        if force_gen[addr] == gen then
            forcing[addr] = nil
        end
    end, { timeout = 700, type = "oneshot" })
end

local function fs_state(w, internal, client)
    if not (hl.dispatch and hl.dsp and hl.dsp.window and hl.dsp.window.fullscreen_state) then
        return
    end
    local addr = addr_of(w)
    -- Client stays borderless (1). Exclusive (2) makes an X11 game
    -- map the cursor across every monitor, so the click misses the
    -- button. layout_aware false sizes to this monitor.
    local spec = {
        internal = internal,
        client = client,
        action = "set",
        layout_aware = false,
        window = w,
    }
    if internal >= 2 then
        mark_force(addr)
    end
    local ok = pcall(function()
        hl.dispatch(hl.dsp.window.fullscreen_state(spec))
    end)
    if not ok and addr ~= "" then
        spec.window = "address:" .. addr
        pcall(function()
            hl.dispatch(hl.dsp.window.fullscreen_state(spec))
        end)
    end
end

-- Cover the screen without telling the game it entered exclusive
-- fullscreen. That claim is what shifts the cursor.
local function dispatch_fs(w)
    fs_state(w, 2, 1)
end

-- Declared below. consider() runs only from timers, after this is set.
local workspace_name

-- Another exclusive game already owns the workspace (its login or a
-- dialog). A maximized game is not that owner: mode 1 still shows the bar.
local function other_game_holds(w)
    local ws = w.workspace
    if not (ws and ws.has_fullscreen == true) or fs_of(w) >= 1 then
        return false
    end
    local holder = ws.fullscreen_window
    if not holder or addr_of(holder) == "" or addr_of(holder) == addr_of(w) then
        return false
    end
    return is_game(holder) and fs_of(holder) >= 2
end

local function consider(w)
    if not w or excluded(w) or not auto_fs_on() or not is_game(w) then
        return
    end
    local addr = addr_of(w)
    if addr == "" or done[addr] then
        return
    end
    -- Fullscreen on special:wine is dropped when the window is moved
    -- back. Wait until it is on a real workspace.
    if workspace_name(w):find("special:wine", 1, true) then
        if not armed[addr .. ":park"] and hl.timer then
            armed[addr .. ":park"] = true
            hl.timer(function()
                armed[addr .. ":park"] = nil
                pcall(consider, w)
            end, { timeout = 300, type = "oneshot" })
        end
        return
    end
    local fs = fs_of(w)
    -- Already covering the screen. A drop in the first moments is the
    -- game restating windowed fullscreen and is covered again. A later
    -- drop is SUPER+F (it often lands on maximized, not on 0) and stays.
    if released[addr] then
        done[addr] = true
        return
    end
    -- Already covering the screen. A drop while we just set it is the
    -- game restating borderless and is covered again. A later drop is
    -- SUPER+F and is not put back.
    if fs >= 2 then
        covered[addr] = true
        yielded[addr] = nil
        return
    end
    if covered[addr] and not forcing[addr] then
        released[addr] = true
        done[addr] = true
        return
    end
    if (tries[addr] or 0) >= 4 then
        done[addr] = true
        return
    end
    if other_game_holds(w) then
        yielded[addr] = true
        return
    end
    if armed[addr] then
        return
    end
    tries[addr] = (tries[addr] or 0) + 1
    armed[addr] = true
    dispatch_fs(w)
    if not hl.timer then
        return
    end
    hl.timer(function()
        armed[addr] = nil
        if done[addr] then
            return
        end
        local hold = false
        pcall(function()
            if workspace_name(w):find("special:wine", 1, true)
                or other_game_holds(w) then
                hold = true
                return
            end
            if excluded(w) or not is_game(w) or not auto_fs_on() then
                done[addr] = true
                hold = true
            end
        end)
        if not hold then
            pcall(consider, w)
        end
    end, { timeout = 500, type = "oneshot" })
end

-- window.open fires inside Hyprland's mapWindow, before its own
-- fullscreen handover for a window opening over a fullscreen one. A
-- fullscreen dispatch from there crashes 0.57 in setFullscreenMode, so
-- every event only schedules the check for after the map.
-- Do not unset fullscreen from window.open: that event fires inside
-- mapWindow, and a fullscreen dispatch there crashes 0.57. A leave is
-- taken back only from the fullscreen event, and only after SUPER+F.
function workspace_name(w)
    local ws = w and w.workspace
    if type(ws) ~= "table" and type(ws) ~= "userdata" then
        return ""
    end
    local ok, name = pcall(function()
        return ws.name
    end)
    if ok and type(name) == "string" then
        return name
    end
    return ""
end

-- The host is parked at map time. If that same window later turns out
-- to be a game (title arrives after map), bring it back and let
-- consider() fullscreen it. The empty desktop never gets a title.
local function release_wine_host(w)
    if not workspace_name(w):find("special:wine", 1, true) then
        return
    end
    if excluded(w) or not is_game(w) then
        return
    end
    local mon = hl.get_active_monitor and hl.get_active_monitor()
    local aw = mon and (mon.activeWorkspace or mon.active_workspace)
    local id = 0
    if type(aw) == "table" then
        id = tonumber(aw.id) or 0
    elseif type(aw) == "number" then
        id = aw
    end
    if id < 1 or not (hl.dispatch and hl.dsp and hl.dsp.window and hl.dsp.window.move) then
        return
    end
    local spec = { workspace = tostring(id), follow = true, window = w }
    local moved = false
    local ok = pcall(function()
        hl.dispatch(hl.dsp.window.move(spec))
        moved = true
    end)
    return ok and moved
end

local function later(w)
    if not hl.timer then
        return
    end
    hl.timer(function()
        local moved = false
        local ok, res = pcall(release_wine_host, w)
        moved = ok and res == true
        -- The move is async. Fullscreening before it lands is discarded.
        if moved then
            hl.timer(function()
                pcall(consider, w)
            end, { timeout = 50, type = "oneshot" })
            return
        end
        pcall(consider, w)
    end, { timeout = 50, type = "oneshot" })
end

-- A game already mapped (reload while it is open) never gets window.open.
if hl.get_windows and hl.timer then
    hl.timer(function()
        local wins = hl.get_windows()
        if type(wins) ~= "table" then
            return
        end
        for i = 1, #wins do
            pcall(later, wins[i])
        end
    end, { timeout = 50, type = "oneshot" })
end

function M.toggle_fullscreen()
    local handled = false
    pcall(function()
        local w = hl.get_active_window and hl.get_active_window()
        if not w or not is_game(w) then
            return
        end
        local addr = addr_of(w)
        if addr == "" then
            return
        end
        handled = true
        if fs_of(w) >= 2 then
            -- One leave. Do not unset again when the game asks: that
            -- pair is the on/off flicker. The suppress rule drops the ask.
            released[addr] = true
            done[addr] = true
            fs_state(w, 0, 0)
        else
            released[addr] = nil
            done[addr] = nil
            dispatch_fs(w)
        end
    end)
    if not handled then
        dispatch_toggle()
    end
end

local function on_fullscreen(w)
    local addr = addr_of(w)
    local was_own = addr ~= "" and own[addr] == true
    if was_own then
        own[addr] = nil
    end
    -- A leave we did not just cause. Remember it and do not dispatch
    -- either way, or the window flashes fullscreen on and off.
    if addr ~= "" and not was_own and covered[addr] and not forcing[addr] then
        local fs = 0
        pcall(function()
            fs = fs_of(w)
        end)
        if fs < 2 then
            released[addr] = true
            done[addr] = true
            return
        end
    end
    if addr ~= "" and released[addr] then
        return
    end
    later(w)
end

if hl.on then
    hl.on("window.open", later)
    hl.on("window.class", later)
    hl.on("window.title", later)
    hl.on("window.fullscreen", on_fullscreen)
    hl.on("window.close", function(w)
        local a = addr_of(w)
        if a ~= "" then
            done[a] = nil
            armed[a] = nil
            armed[a .. ":park"] = nil
            yielded[a] = nil
            covered[a] = nil
            tries[a] = nil
            own[a] = nil
            released[a] = nil
            forcing[a] = nil
            force_gen[a] = nil
            leaving[a] = nil
        end
        -- A login window had the workspace. The game behind it can
        -- take exclusive fullscreen once that window is gone.
        if not hl.timer or not hl.get_windows then
            return
        end
        hl.timer(function()
            local wins = hl.get_windows()
            if type(wins) ~= "table" then
                return
            end
            for i = 1, #wins do
                local o = wins[i]
                if (type(o) == "table" or type(o) == "userdata") and yielded[addr_of(o)] then
                    pcall(consider, o)
                end
            end
        end, { timeout = 50, type = "oneshot" })
    end)
end

return M
