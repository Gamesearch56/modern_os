package.path = "./?.lua;" .. package.path
local q, execs, handlers, rules = {}, {}, {}, {}
hl = {
  timer = function(fn, o) q[#q+1] = {fn=fn, t=o.timeout} return {} end,
  on = function(e, f) handlers[e] = f end, dispatch = function() end,
  dsp = { exec_cmd = function(c, r) execs[#execs+1] = c .. (r and r.workspace and (" [" .. r.workspace .. "]") or "") return c end, window = { move = function() end } },
  window_rule = function(r) r.on = true; r.set_enabled = function(self, v) self.on = v end; rules[#rules+1] = r; return r end,
  get_windows = function() return {} end, exec_cmd = function() end, env = function() end,
}
local function run(n) for _ = 1, n do if #q == 0 then return end local t = table.remove(q, 1); local ok, e = pcall(t.fn); if not ok then print("TIMER ERR", e) end end end
require("modules.session_apps").on_start()
run(3)  -- first readiness check and two re-arms
print("before reload, started:", #execs)
-- Reload: timers dropped, modules re-parsed
q = {}
for k in pairs(package.loaded) do if k:match("^modules%.") then package.loaded[k] = nil end end
require("modules.session_apps")
run(200)
print("after reload, started:", #execs)
for _, c in ipairs(execs) do print("  ", c) end
-- second reload after everything: starts nothing more
q = {}
for k in pairs(package.loaded) do if k:match("^modules%.") then package.loaded[k] = nil end end
require("modules.session_apps")
run(200)
print("after a late reload:", #execs)
-- Closing windows. This process is alive; pid 4194305 cannot exist.
local self = tonumber((io.open("/proc/self/stat"):read("*a")):match("^%d+"))
local function close(class, pid, steps)
  local before = #execs
  q = {}
  handlers["window.close"]({ address = "0x1", class = class, pid = pid })
  run(steps or 50)
  return #execs - before
end
print("closed and ended, started:", close("some-tool", 4194305))
print("closed web app, started:", close("vivaldi-mail.proton.me__-Default", self))
-- One timer: the app was asked for its window, which is not there yet.
print("closed to the tray, started:", close("some-tool", self, 1), #rules, rules[1].match.class, rules[1].workspace, rules[1].on)
handlers["window.open"]({ address = "0x2", class = "some-tool", workspace = { name = "special:background" } })
print("window is back, rule on:", rules[1].on)
run(50)
print("closed again, started:", close("some-tool", self, 1), rules[2].on)
run(50)
print("no window came, rule on:", rules[2].on)
