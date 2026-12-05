-- Hyprimate for Omarchy (hyprimate): the Hyprland side.
--
-- ~/.config/hypr/hyprland.lua loads this file with the line below, which
-- bin/hyprimate-build offers to add:
--
--   pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/plugins/hyprimate/hypr/init.lua")
--
-- It loads the hyprimate plugin that bin/hyprimate-build installed and applies
-- the settings from the bar panel (~/.config/omarchy/hyprimate.json). Both
-- happen on every config pass: Hyprland unloads a plugin a pass stops asking
-- for, and a plugin's settings reset when it loads.
--
-- Nothing is loaded when the plugin is switched off in the panel, has not been
-- built, was built for another Hyprland version, or when Hyprland stopped while
-- loading it last time (the load guard: the panel offers to try again).

local HOME = os.getenv("HOME") or ""
local DATA = HOME .. "/.local/share/hyprimate"
local LIBRARY = DATA .. "/hyprimate.so"
local BUILD_INFO = DATA .. "/build-info"
local LOAD_GUARD = DATA .. "/load-guard"
local SETTINGS = HOME .. "/.config/omarchy/hyprimate.json"
local LOAD_GUARD_MS = 15000
local MAX_BYTES = 65536

local function read(path)
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local text = file:read(MAX_BYTES)
  file:close()
  return text
end

local function exists(path)
  local file = io.open(path, "r")
  if file then
    file:close()
  end
  return file ~= nil
end

local function loaded()
  local ok, plugins = pcall(hl.get_loaded_plugins)
  if ok and type(plugins) == "table" then
    for _, plugin in ipairs(plugins) do
      if plugin.name == "hyprimate" then
        return true
      end
    end
  end
  return false
end

-- The Hyprland version the plugin was built for.
local function built_for()
  return (read(BUILD_INFO) or ""):match("hyprland=([%w%._%-]+)")
end

-- The load guard names the Hyprland instance that wrote it. Left by an earlier
-- instance, Hyprland stopped while starting the plugin: it stays off until the
-- panel's Try again. Left by this one, Hyprland is still running, so it is no
-- crash guard: the load just didn't take.
local INSTANCE = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""

local function guard_from_this_instance()
  return INSTANCE ~= "" and ((read(LOAD_GUARD) or ""):match("^(%S+)") == INSTANCE)
end

local function crash_guard()
  return exists(LOAD_GUARD) and not guard_from_this_instance()
end

-- ------------------------------------------------------------ settings

-- A hyprimate setting path, such as window:options:paper:crumpliness.
local function valid_key(key)
  return type(key) == "string" and #key <= 128
    and (key:match("^window:[%w_:]+$") or key:match("^workspace:[%w_:]+$") or key:match("^wallpaper:[%w_:]+$")) ~= nil
    and not key:find("::", 1, true) and key:sub(-1) ~= ":"
end

-- Booleans, finite numbers, names (paper, top,left) and 0xAARRGGBB colours.
local function clean_value(value)
  if type(value) == "boolean" then
    return value
  end
  if type(value) == "number" then
    if value ~= value or value == math.huge or value == -math.huge then
      return nil
    end
    return math.tointeger(value) or value
  end
  if type(value) == "string" and #value <= 64 then
    if value:match("^0[xX]%x+$") then
      return math.tointeger(tonumber(value))
    end
    if value:match("^[%w_%.,%-]*$") then
      return value
    end
  end
  return nil
end

-- The settings file: { "enabled": true, "values": { "window:style": "paper", ... } }.
-- Every value is a scalar under a key with a colon in it, so patterns read it
-- without a JSON parser; anything else is skipped.
local function read_settings()
  local settings = { enabled = true, values = {} }
  local text = read(SETTINGS)
  if not text then
    return settings
  end
  local values = text:match('"values"%s*:%s*(%b{})') or ""
  if text:gsub('"values"%s*:%s*%b{}', "", 1):match('"enabled"%s*:%s*false') then
    settings.enabled = false
  end
  for key, value in values:gmatch('"([%w_]+:[%w_:]+)"%s*:%s*"([^"\\\n]*)"') do
    if valid_key(key) then
      settings.values[key] = clean_value(value)
    end
  end
  for key, raw in values:gmatch('"([%w_]+:[%w_:]+)"%s*:%s*([%w%.%-%+]+)') do
    if valid_key(key) then
      local value
      if raw == "true" or raw == "false" then
        value = raw == "true"
      else
        value = tonumber(raw)
      end
      if value ~= nil then
        settings.values[key] = clean_value(value)
      end
    end
  end
  return settings
end

-- window:options:paper:crumpliness = 0.6  ->  { window = { options = { paper = { crumpliness = 0.6 } } } }
local function nest(key, value)
  local root = {}
  local node = root
  local parts = {}
  for part in key:gmatch("[^:]+") do
    parts[#parts + 1] = part
  end
  for i = 1, #parts - 1 do
    node[parts[i]] = {}
    node = node[parts[i]]
  end
  node[parts[#parts]] = value
  return root
end

local errors = {}

-- One hl.config call per setting, so a setting hyprimate rejects costs only itself.
local function set(key, value)
  value = clean_value(value)
  if not valid_key(key) or value == nil then
    return false
  end
  local ok, err = pcall(hl.config, { plugin = { hyprimate = nest(key, value) } })
  errors[key] = not ok and tostring(err) or nil
  if not ok then
    print("hyprimate: " .. key .. ": " .. tostring(err))
  end
  return ok
end

local function apply(settings)
  if not loaded() then
    return
  end
  local keys = {}
  for key in pairs(settings.values) do
    keys[#keys + 1] = key
  end
  -- A style or variant before the settings under it.
  table.sort(keys, function(a, b)
    return #a < #b or (#a == #b and a < b)
  end)
  for _, key in ipairs(keys) do
    set(key, settings.values[key])
  end
end

-- ------------------------------------------------------------ loading

local settings = read_settings()
local load_error = ""

if settings.enabled and exists(LIBRARY) and built_for() == hl.version() then
  if loaded() then
    pcall(hl.plugin.load, LIBRARY) -- keep asking for it, or this pass unloads it
  elseif not crash_guard() then
    -- The guard has to be on disk before loading: if starting the plugin
    -- crashes Hyprland, it is what keeps the next login from crashing too.
    -- Without it, hyprimate is not started at all.
    local guard = io.open(LOAD_GUARD, "w")
    local written = guard ~= nil and guard:write(INSTANCE ~= "" and INSTANCE or "unknown", "\n") ~= nil
    local closed = guard ~= nil and guard:close() == true
    if written and closed and exists(LOAD_GUARD) then
      local ok, err = pcall(hl.plugin.load, LIBRARY)
      if not ok then
        load_error = tostring(err)
        print("hyprimate: could not load " .. LIBRARY .. ": " .. load_error)
      end
    else
      load_error = "It could not write " .. LOAD_GUARD .. "."
      print("hyprimate: not started: " .. load_error)
    end
  end
end

apply(settings)

-- The guard comes off once Hyprland has run with the plugin for a while, or
-- exits cleanly. Loading reruns the config, which drops the timers of the pass
-- before, so every pass that finds the plugin loaded starts the timer again.
if loaded() and exists(LOAD_GUARD) then
  hl.timer(function()
    if loaded() then
      os.remove(LOAD_GUARD)
    end
  end, { timeout = LOAD_GUARD_MS, type = "oneshot" })
end

hl.on("hyprland.shutdown", function()
  if loaded() then
    os.remove(LOAD_GUARD)
  end
end)

-- ------------------------------------------------------------ shell API

function hyprimate_omarchy_set(key, value)
  return loaded() and set(key, value)
end

function hyprimate_omarchy_status()
  local failed = {}
  for key in pairs(errors) do
    failed[#failed + 1] = '"' .. key .. '"'
  end
  table.sort(failed)
  return string.format('{"hooked":true,"loaded":%s,"guard":%s,"loadError":"%s","failedKeys":[%s]}',
    tostring(loaded()), tostring(crash_guard()),
    (load_error:gsub('[%c"\\]', " ")), table.concat(failed, ","))
end
