-- Session autostart: spawn on login/respawn onto special:background.
-- Mail, calendar, and WhatsApp are one Vivaldi process (--app windows).
-- A process-wide workspace rule would also hide the browser, so each
-- mapped app window is moved after it has a class. Super+Q / taskbar
-- still own interactive park.
local config = require("modules.config")
local paths = require("modules.paths")
local workspaces = require("modules.workspaces")
local direct_app = require("modules.session_direct_apps")

local ok_match, match = pcall(require, "modules.session_match")
if not ok_match or type(match) ~= "table" then
    error("modules.session_match required (restow hypr)")
end

local M = {}
local shutting_down = false

-- What login autostart did and when (~/.local/state/modern/autostart.log).
local function note(text)
    local home = os.getenv("HOME") or ""
    local dir = (os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")) .. "/modern"
    local f = io.open(dir .. "/autostart.log", "a")
    if f then
        f:write(os.date("%Y-%m-%dT%H:%M:%S") .. " " .. text .. "\n")
        f:close()
    end
end

note("session_apps loaded")

-- A timer handle that nothing holds on to can be collected before it
-- fires, and its callback then never runs: at login only the first app
-- (started without a timer) opened, and the network wait, which re-arms
-- itself, started nothing at all. Every timer here is kept until it ran.
local function after(ms, fn, what)
    if not hl.timer then
        fn()
        return
    end
    local keep = _G.__modern_as_timers
    if type(keep) ~= "table" then
        keep = {}
        _G.__modern_as_timers = keep
    end
    local slot = {}
    keep[slot] = true
    slot.handle = hl.timer(function()
        keep[slot] = nil
        if what then
            note("timer " .. what .. " fired")
        end
        fn()
    end, { timeout = ms, type = "oneshot" })
end

local function pin_background()
    if workspaces.pin_background then
        workspaces.pin_background()
    end
end

local function addrs()
    local t = _G.__modern_as_addrs
    if type(t) ~= "table" then
        t = {}
        _G.__modern_as_addrs = t
    end
    return t
end

local function autostart_ids()
    local list = config.value("general.autostart", {})
    return type(list) == "table" and list or {}
end

local function in_autostart(name)
    local want = match.norm(name)
    if want == "" then
        return false
    end
    for _, id in ipairs(autostart_ids()) do
        if match.norm(id) == want then
            return true
        end
    end
    return false
end

local function desktop_for_window(w)
    local addr = tostring(w and w.address or "")
    if addr ~= "" then
        local known = addrs()[addr]
        if type(known) == "string" and known ~= "" and in_autostart(known) then
            return known
        end
    end
    for _, id in ipairs(autostart_ids()) do
        if match.window_matches(w, id) then
            return match.stem(id)
        end
    end
    return ""
end

local function remember(w, name)
    local addr = tostring(w and w.address or "")
    if addr ~= "" and name ~= "" then
        addrs()[addr] = name
    end
end

local function forget(w)
    local addr = tostring(w and w.address or "")
    if addr ~= "" then
        addrs()[addr] = nil
    end
end

local function class_of(w)
    local ok, class = pcall(function() return w.class end)
    return ok and tostring(class or "") or ""
end

local function pid_of(w)
    local ok, pid = pcall(function() return w.pid end)
    pid = ok and tonumber(pid) or nil
    return pid and pid > 1 and math.floor(pid) or nil
end

local function running(pid)
    local f = io.open("/proc/" .. pid .. "/stat", "r")
    if not f then
        return false
    end
    local s = f:read("*a") or ""
    f:close()
    -- "pid (name) state": a zombie has ended.
    return s:match("^.*%)%s+(%a)") ~= "Z"
end

-- A mail notice uses the same app id as the inbox. Closing the notice
-- must not start a second Proton Mail while the inbox is still mapped.
local function another_open(name, closed_addr)
    if not hl.get_windows then
        return false
    end
    local wins = hl.get_windows()
    if type(wins) ~= "table" then
        return false
    end
    for i = 1, #wins do
        local w = wins[i]
        if (type(w) == "table" or type(w) == "userdata") and tostring(w.address or "") ~= closed_addr then
            if match.window_matches(w, name) then
                return true
            end
        end
    end
    return false
end

local function workspace_name(w)
    local ws = w and w.workspace
    if type(ws) == "table" or type(ws) == "userdata" then
        local ok, name = pcall(function()
            return ws.name
        end)
        if ok and name ~= nil then
            return tostring(name)
        end
    end
    return tostring(ws or "")
end

local function on_special(w)
    local n = workspace_name(w)
    return n:find("special:background", 1, true) ~= nil or n == "background"
end

local function move_to_background(w)
    if not (hl.dispatch and hl.dsp and hl.dsp.window and hl.dsp.window.move) then
        return
    end
    -- Create the special workspace if this is the first park, then
    -- close it so the moved window is not left on screen.
    pin_background()
    -- A window object is what the compositor accepts. An address string
    -- without the 0x prefix is a silent no-op.
    -- Dispatch does not error when the move is ignored, so try the
    -- window and the address. One of the two sticks once the window
    -- has a workspace.
    -- The selector runs while the dispatch is built. An expired window
    -- object is a runtime error unless that build is inside pcall.
    local addr = ""
    pcall(function()
        addr = tostring(w and w.address or ""):gsub("^address:", "")
    end)
    if addr ~= "" and not addr:lower():find("^0x") then
        addr = "0x" .. addr
    end
    local ok = pcall(function()
        hl.dispatch(hl.dsp.window.move({
            workspace = "special:background",
            follow = false,
            window = w,
        }))
    end)
    if ok or addr == "" then
        return
    end
    pcall(function()
        hl.dispatch(hl.dsp.window.move({
            workspace = "special:background",
            follow = false,
            window = "address:" .. addr,
        }))
    end)
end

local function on_window(w)
    local name = desktop_for_window(w)
    if name == "" then
        return
    end
    remember(w, name)
    local spawn = _G.__modern_as_spawn
    if type(spawn) ~= "table" or not spawn[name] then
        return
    end
    if on_special(w) then
        spawn[name] = nil
        return
    end
    move_to_background(w)
end

local function mark_spawn(name)
    local t = _G.__modern_as_spawn
    if type(t) ~= "table" then
        t = {}
        _G.__modern_as_spawn = t
    end
    t[name] = true
    after(20000, function()
        if type(_G.__modern_as_spawn) == "table" then
            _G.__modern_as_spawn[name] = nil
        end
    end)
end

local function launch_name(name)
    -- MODERN_LAUNCH_QUIET: a start out of sight is no launch the user
    -- waits for, so the dock icon does not bounce and the pointer does
    -- not turn busy (modern-launch arm_busy).
    local cmd = direct_app[name] or ("env MODERN_LAUNCH_QUIET=1 " .. paths.modern_launch .. " " .. name)
    pin_background()
    mark_spawn(name)
    -- Vivaldi: no process rule. The decryption warning has no app class;
    -- a process rule parked it on the hidden workspace, so the browser
    -- looked like it never opened. Its app windows land hidden by their
    -- class (windowrules.lua), and on_window parks a late one.
    -- Any other app opens its first window on the hidden workspace
    -- straight away (Hyprland follows the started process). Moved only
    -- after it opened, it showed on workspace 1 for a moment first.
    -- An app that hands its window to a forked process still gets moved
    -- by on_window.
    local rules = nil
    if not direct_app[name] then
        rules = { workspace = "special:background silent" }
    end
    note("start " .. name .. (rules and " (opens hidden)" or "") .. ": " .. cmd)
    if hl.dispatch and hl.dsp and hl.dsp.exec_cmd then
        local ok = pcall(function()
            hl.dispatch(hl.dsp.exec_cmd(cmd, rules))
        end)
        if not ok then
            pcall(function()
                hl.dispatch(hl.dsp.exec_cmd(cmd))
            end)
        end
    elseif hl.exec_cmd then
        hl.exec_cmd(cmd, rules)
    end
end

-- Proton VPN's X only hides its window; the app goes on in the tray.
-- Started again, the running app shows that window. It is not a child of
-- this start, so the exec rule does not catch it: it opened on the
-- workspace in use, was moved away, and Hyprland then focused it, which
-- opens special:background. A rule for its class places it there at once
-- and without focus. The rule is only on meanwhile, so an app started
-- from the launcher later still opens where the user is.
local function return_rule(name, class)
    if class == "" or not hl.window_rule then
        return nil
    end
    local ok, rule = pcall(hl.window_rule, {
        name = "modern-bg-return-" .. name,
        match = { class = "^" .. class:gsub("[^%w_%-]", "\\%0") .. "$" },
        workspace = "special:background silent",
    })
    return ok and rule or nil
end

local function back_state()
    local t = _G.__modern_as_back
    if type(t) ~= "table" then
        t = {}
        _G.__modern_as_back = t
    end
    return t
end

local function end_return(name)
    local run = back_state()[name]
    back_state()[name] = nil
    if run and run.rule then
        pcall(function() run.rule:set_enabled(false) end)
    end
end

-- The app may also still be quitting and then not answer, so look again.
local function bring_back(name, class, pid)
    if back_state()[name] then
        return
    end
    local run = {}
    back_state()[name] = run
    local function look(waits, i)
        after(waits[i], function()
            if back_state()[name] ~= run or shutting_down then
                return
            end
            if not running(pid) then
                end_return(name)
                launch_name(name)
            elseif i == 1 then
                run.rule = return_rule(name, class)
                note("closed " .. name .. ": still running, its window goes to the background")
                launch_name(name)
                look(waits, 2)
            elseif waits[i + 1] then
                look(waits, i + 1)
            else
                end_return(name)
            end
        end)
    end
    look({ 400, 3000, 10000 }, 1)
end

-- The app class often arrives after the first map event. While the
-- spawn mark is set, look again so a late class still leaves workspace 1.
local function each_window(fn)
    if not hl.get_windows then
        return
    end
    local wins = hl.get_windows()
    if type(wins) ~= "table" then
        return
    end
    local list = wins
    if #wins == 0 then
        list = {}
        for _, w in pairs(wins) do
            list[#list + 1] = w
        end
    end
    for i = 1, #list do
        if type(list[i]) == "table" or type(list[i]) == "userdata" then
            fn(list[i])
        end
    end
end

local function retry_background()
    each_window(on_window)
end

local function arm_background_retries()
    for _, wait in ipairs({ 600, 1800, 4500 }) do
        after(wait, retry_background)
    end
end

-- Web apps are optional (installer ticks, `modern webapps add`): an
-- autostart id whose launcher entry is not installed must not open a
-- Vivaldi --app window anyway.
local function desktop_present(name)
    local home = os.getenv("HOME") or ""
    local dirs = { (os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")) }
    for d in string.gmatch(os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share", "[^:]+") do
        dirs[#dirs + 1] = d
    end
    for _, d in ipairs(dirs) do
        local f = io.open(d .. "/applications/" .. name .. ".desktop", "r")
        if f then
            f:close()
            return true
        end
    end
    return false
end

-- Login sets the theme, and that reloads Hyprland's config a second or
-- so after the start. A reload drops every pending timer, and the start
-- event does not come again: whatever autostart had not opened yet was
-- never opened. So the apps still to open are kept in a file for this
-- session; a reload reads it and carries on (resume, at the end).
local PENDING_MAX_AGE = 300

local function pending_path()
    return (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/modern-autostart-pending"
end

local function write_pending(names, since)
    if #names == 0 then
        os.remove(pending_path())
        return
    end
    local f = io.open(pending_path(), "w")
    if f then
        f:write(tostring(since or os.time()) .. "\n" .. table.concat(names, "\n") .. "\n")
        f:close()
    end
end

-- names, and when login started them; nil when nothing is left or the
-- file is from long ago (a reload late in the session starts nothing).
local function read_pending()
    local f = io.open(pending_path(), "r")
    if not f then
        return nil
    end
    local since = tonumber(f:read("*l") or "")
    local names = {}
    for line in f:lines() do
        if line:match("%S") then
            names[#names + 1] = line
        end
    end
    f:close()
    if not since or os.time() - since > PENDING_MAX_AGE or #names == 0 then
        os.remove(pending_path())
        return nil
    end
    return names, since
end

-- Takes a name off the list before it starts, so a reload in between
-- cannot start it twice.
local function take_pending(name)
    local names, since = read_pending()
    if not names then
        return
    end
    local left = {}
    for _, n in ipairs(names) do
        if n ~= name then
            left[#left + 1] = n
        end
    end
    write_pending(left, since)
end

local function login_names()
    local names = {}
    for _, id in ipairs(autostart_ids()) do
        local name = match.stem(id)
        if name ~= "" and not desktop_present(name) then
            note("skip " .. name .. ": no " .. name .. ".desktop")
        elseif name ~= "" then
            names[#names + 1] = name
        end
    end
    return names
end

local function start_apps()
    pin_background()
    local names = read_pending() or {}
    local delay = 0
    for _, name in ipairs(names) do
        if delay <= 0 then
            take_pending(name)
            launch_name(name)
        else
            after(delay, function()
                take_pending(name)
                launch_name(name)
            end, "start " .. name)
        end
        delay = delay + 200
    end
    arm_background_retries()
end

-- Vivaldi checks for a notification service once, at launch. If mail
-- starts first, every later message is its own tiled window.
local function notifier_ready()
    local ok_f, f = pcall(io.popen, "busctl --user status org.freedesktop.Notifications >/dev/null 2>&1; printf %s $?", "r")
    if not ok_f or not f then
        return false
    end
    local s = f:read("*a") or ""
    f:close()
    return s:match("^0$") ~= nil
end

-- Mail, calendar and WhatsApp are web pages: opened before the network
-- is up, Proton shows "Es ist ein Problem aufgetreten" and stays there.
-- A default route is the sign that a connection is up.
local function network_ready()
    local ok_f, f = pcall(io.popen, "ip route show default 2>/dev/null", "r")
    if not ok_f or not f then
        return true
    end
    local s = f:read("*a") or ""
    f:close()
    return s:match("%S") ~= nil
end

local bus_tries = 0

-- An error inside a timer callback is dropped without a word, and the
-- apps then never start: every step runs guarded, and an error is noted
-- and the apps start anyway.
local function guarded(what, fn)
    local ok, err = xpcall(fn, debug and debug.traceback or tostring)
    if not ok then
        note(what .. " failed: " .. tostring(err))
    end
    return ok
end

local function start_apps_guarded()
    note("starting apps: " .. table.concat(read_pending() or {}, ", "))
    guarded("start_apps", start_apps)
end

local start_when_ready
start_when_ready = function()
    bus_tries = bus_tries + 1
    local notes, net = false, true
    guarded("notifier check", function() notes = notifier_ready() end)
    guarded("network check", function() net = network_ready() end)
    if bus_tries == 1 or bus_tries % 8 == 0 then
        note("try " .. bus_tries .. ": notifications " .. tostring(notes) .. ", network " .. tostring(net))
    end
    -- 10 s at most: an offline login still gets its apps.
    if (notes and net) or bus_tries >= 40 then
        start_apps_guarded()
        return
    end
    after(250, start_when_ready)
end

function M.on_start()
    note("on_start (timer " .. tostring(hl.timer ~= nil) .. ")")
    guarded("pin_background", pin_background)
    guarded("pending list", function()
        write_pending(login_names())
    end)
    after(250, start_when_ready, "first readiness check")
end

-- A config reload during login: carry on with the apps not opened yet.
local function resume()
    local names = read_pending()
    if not names then
        return
    end
    note("config reloaded during login; still to open: " .. table.concat(names, ", "))
    after(250, start_when_ready, "readiness check after reload")
end

if hl.on and not _G.__modern_session_hooked then
    _G.__modern_session_hooked = true
    -- While login autostart is placing windows, every window event is
    -- logged with what the window says about itself at that moment, so
    -- a window that shows on workspace 1 first can be traced.
    local function field(w, key)
        local ok, v = pcall(function() return w[key] end)
        return ok and tostring(v or "") or "?"
    end
    local function traced(event)
        return function(w)
            if read_pending() or next(_G.__modern_as_spawn or {}) ~= nil then
                note(event .. " class=" .. field(w, "class") .. " initial=" .. field(w, "initial_class") .. "|" .. field(w, "initialClass")
                    .. " title=" .. field(w, "title") .. " ws=" .. workspace_name(w))
            end
            on_window(w)
        end
    end
    hl.on("window.open_early", traced("open_early"))
    local opened = traced("open")
    hl.on("window.open", function(w)
        opened(w)
        local name = desktop_for_window(w)
        if name ~= "" and back_state()[name] then
            end_return(name)
        end
    end)
    hl.on("window.class", traced("class"))
    hl.on("window.title", on_window)
    hl.on("hyprland.shutdown", function()
        shutting_down = true
    end)
    hl.on("window.close", function(w)
        if shutting_down then
            return
        end
        local closed = tostring(w and w.address or "")
        local name = desktop_for_window(w)
        forget(w)
        if name == "" or not in_autostart(name) or another_open(name, closed) then
            return
        end
        local busy = _G.__modern_as_busy
        if type(busy) ~= "table" then
            busy = {}
            _G.__modern_as_busy = busy
        end
        if busy[name] then
            return
        end
        -- The web apps share Vivaldi's process, which always goes on.
        local pid = not direct_app[name] and pid_of(w) or nil
        if pid and hl.timer then
            bring_back(name, class_of(w), pid)
            return
        end
        busy[name] = true
        launch_name(name)
        if hl.timer then
            hl.timer(function()
                if type(_G.__modern_as_busy) == "table" then
                    _G.__modern_as_busy[name] = nil
                end
            end, { timeout = 8000, type = "oneshot" })
        end
    end)
end

-- A reload drops the address map. Remember windows that are already
-- open so closing one still relaunches that app.
local function seed_open()
    if not hl.get_windows then
        return
    end
    local wins = hl.get_windows()
    if type(wins) ~= "table" then
        return
    end
    for i = 1, #wins do
        local w = wins[i]
        if type(w) == "table" or type(w) == "userdata" then
            local name = desktop_for_window(w)
            if name ~= "" then
                remember(w, name)
            end
        end
    end
end

if hl.timer then
    hl.timer(seed_open, { timeout = 300, type = "oneshot" })
else
    seed_open()
end

-- Cold boot maps the apps before any spawn mark exists, and the first
-- move is overwritten by that placement. Keep correcting until login
-- has finished. Later raises are left alone.
local function park_open_apps()
    each_window(function(w)
        if desktop_for_window(w) ~= "" and not on_special(w) then
            move_to_background(w)
        end
    end)
end

if not _G.__modern_bg_startup_park then
    _G.__modern_bg_startup_park = true
    if hl.timer then
        for _, wait in ipairs({ 500, 2000, 5000, 10000, 15000 }) do
            hl.timer(park_open_apps, { timeout = wait, type = "oneshot" })
        end
    else
        park_open_apps()
    end
end

guarded("resume", resume)

return M
