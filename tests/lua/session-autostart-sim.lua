package.path = "./?.lua;" .. package.path
local q, execs = {}, {}
hl = {
  timer = function(fn, o) q[#q+1] = {fn=fn, t=o.timeout} return {} end,
  on = function() end, dispatch = function() end,
  dsp = { exec_cmd = function(c, r) execs[#execs+1] = c .. (r and r.workspace and (" [" .. r.workspace .. "]") or "") return c end, window = { move = function() end } },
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
