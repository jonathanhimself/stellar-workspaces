-- Hyprland owns windows and real workspace IDs. Slots are ordered, per output,
-- and can exist before Hyprland materializes them (empty pins and the spare).
local M = {}
local stock = require("default.hypr.monitor-workspaces")
local state = require("default.hypr.paths").state_home .. "/omarchy/stellar-pins"
local session = os.getenv("XDG_RUNTIME_DIR") .. "/hypr/" .. os.getenv("HYPRLAND_INSTANCE_SIGNATURE") .. "/stellar-stacks"
local stacks, pins, pinOrder, homes = {}, {}, {}, {}
local last, timer

-- Monique regenerates monitors.lua on hotplug. Keep its display configuration,
-- not the static workspace assignments, without editing generated files.
function M.monitors()
  local rule = hl.workspace_rule
  hl.workspace_rule = function(spec)
    if spec.monitor and tonumber(spec.workspace) then
      local rest = {}
      for key, value in pairs(spec) do
        if key ~= "workspace" and key ~= "monitor" and key ~= "default" and key ~= "persistent" then rest[key] = value end
      end
      if not next(rest) then return end
      rest.workspace = spec.workspace
      return rule(rest)
    end
    return rule(spec)
  end
  local ok, err = pcall(require, "hypr.monitors")
  hl.workspace_rule = rule
  if not ok then error(err) end
end

local function save(path, text)
  local file = assert(io.open(path .. ".tmp", "w"))
  assert(file:write(text))
  assert(file:close())
  assert(os.rename(path .. ".tmp", path))
end

local function append(t, key, value)
  if not t[key] then t[key] = {} end
  table.insert(t[key], value)
end

local function restore()
  local file = io.open(session, "r")
  if file then
    for line in file:lines() do
      local output, id, home = line:match("^([^\t]+)\t(%d+)\t%d+\t(.+)$")
      if id then
        id = tonumber(id)
        append(stacks, output, id)
        homes[id] = home
      end
    end
    file:close()
  end
  file = io.open(state, "r")
  if not file then return end
  for line in file:lines() do
    local id, identity = line:match("^(%d+)\t(.+)$")
    if id then
      id = tonumber(id)
      pins[id] = identity
      append(pinOrder, identity, id)
    end
  end
  file:close()
end

local function savePins(identities)
  local order, seen, text = {}, {}, {}
  local function add(id)
    if pins[id] and not seen[id] then
      seen[id] = true
      append(order, pins[id], id)
      text[#text + 1] = id .. "\t" .. pins[id] .. "\n"
    end
  end
  for output in pairs(identities) do
    for _, id in ipairs(stacks[output] or {}) do add(id) end
  end
  -- A disconnected display's empty pins have no live stack.
  for _, list in pairs(pinOrder) do
    for _, id in ipairs(list) do add(id) end
  end
  pinOrder = order
  save(state, table.concat(text))
end

local function indexOf(list, id)
  for i, value in ipairs(list) do if value == id then return i end end
end

local function focus(monitor, id)
  if not monitor.focused then hl.dispatch(hl.dsp.focus({ monitor = monitor.name })) end
  if id ~= monitor.active_workspace.id then hl.dispatch(hl.dsp.focus({ workspace = tostring(id) })) end
end

local function refresh()
  local identities = stock.identities()
  local outputs, connected, active, occupied, owner = {}, {}, {}, {}, {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror and monitor.active_workspace and identities[monitor.name] then
      outputs[#outputs + 1] = monitor.name
      connected[identities[monitor.name]] = monitor.name
      active[monitor.name] = monitor.active_workspace.id
    end
  end
  if #outputs == 0 then return end
  for _, win in ipairs(hl.get_windows()) do
    -- Special workspaces such as qconsole have no numeric ID.
    local ws = win.mapped and not win.pinned and win.workspace
    local id = ws and ws.id
    if id then occupied[id] = true end
  end
  local ids, serial = {}, 99
  for _, ws in ipairs(hl.get_workspaces()) do
    local id = ws.id
    if id and id > 0 and not ws.special and ws.monitor then
      serial = math.max(serial, id)
      local name = ws.monitor.name
      if occupied[id] or active[name] == id then
        owner[id] = name
        ids[#ids + 1] = id
      end
    end
  end
  table.sort(ids)
  table.sort(outputs)
  for _, list in pairs(stacks) do
    for _, id in ipairs(list) do serial = math.max(serial, id) end
  end
  for id in pairs(pins) do serial = math.max(serial, id) end

  local nextStacks, nextHomes, text = {}, {}, {}
  for _, output in ipairs(outputs) do
    local identity = identities[output]
    local list, seen = {}, {}
    local spare
    local function add(id)
      if seen[id] or (owner[id] and owner[id] ~= output) then return end
      if owner[id] or pins[id] == identity then
        list[#list + 1] = id
        seen[id] = true
      elseif not pins[id] and not hl.get_workspace(id) then
        spare = id
      end
    end
    for _, id in ipairs(stacks[output] or {}) do add(id) end
    for _, id in ipairs(pinOrder[identity] or {}) do add(id) end
    for _, id in ipairs(ids) do if owner[id] == output then add(id) end end
    local tail = list[#list]
    if not tail or occupied[tail] or pins[tail] then
      if not spare then serial = serial + 1 end
      list[#list + 1] = spare or serial
    end
    nextStacks[output] = list
    for _, id in ipairs(list) do
      local home = pins[id] or homes[id]
      if not home or (connected[home] and not pins[id]) then home = identity end
      nextHomes[id] = home
      local flags = (active[output] == id and 1 or 0) + (pins[id] and 2 or 0) + (occupied[id] and 4 or 0)
      text[#text + 1] = table.concat({output, id, flags, home}, "\t") .. "\n"
    end
  end
  stacks, homes = nextStacks, nextHomes
  local content = table.concat(text)
  if content ~= last then
    save(session, content)
    last = content
  end
end

-- Never dispatch inside monitor teardown or while a closing window is still
-- in the compositor's window list. One timer covers a burst of related events.
local function schedule()
  if timer then return end
  timer = hl.timer(function()
    timer = nil
    refresh()
  end, { type = "oneshot", timeout = 20 })
end

local function send(monitor, id, win, follow)
  if not win or not win.workspace or win.workspace.special or win.pinned or win.workspace.id == id then return end
  local original = hl.get_active_monitor()
  if not hl.get_workspace(id) and not monitor.focused then
    hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
  end
  hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), window = "address:" .. win.address, follow = follow }))
  local ws = hl.get_workspace(id)
  if ws and ws.monitor and ws.monitor.name ~= monitor.name then
    hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
  end
  if not follow and original and not original.focused then hl.dispatch(hl.dsp.focus({ monitor = original.name })) end
end

local function transfer(output, id, target)
  local dest = stacks[target]
  if not dest or target == output then return end
  local src = stacks[output]
  local pos = indexOf(src, id)
  if pos == #src then return end
  local ws = hl.get_workspace(id)
  if ws then hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = target })) end
  table.remove(src, pos)
  table.insert(dest, #dest, id)
  homes[id] = stock.identities()[target]
  if pins[id] then pins[id] = homes[id] end
end

-- Slot numbers are for shortcuts. The shell uses IDs so late clicks cannot
-- move the wrong window or workspace if an earlier slot just disappeared.
function M.action(op, requested, value, arg)
  return function()
    if timer or not last then refresh() end
    local monitor = requested and hl.get_monitor(requested) or hl.get_active_monitor()
    if not monitor or (requested and requested ~= monitor.name) then return end
    local output = monitor.name
    local list = stacks[output]
    if not list then return end
    local current = indexOf(list, monitor.active_workspace.id)
    if op == "slot" or op == "step" then
      local slot = value == 0 and #list or value
      if op == "step" then
        if not current then return end
        slot = (current - 1 + value) % #list + 1
      end
      local id = list[slot]
      if not id then return end
      if arg then send(monitor, id, hl.get_active_window(), arg == "follow") else focus(monitor, id) end
    elseif op == "activate" then
      if hl.get_window("address:" .. value) then hl.dispatch(hl.dsp.focus({ window = "address:" .. value })) end
    else
      local pos = indexOf(list, value)
      if not pos then return end
      if op == "choose" then focus(monitor, value)
      elseif op == "send" then send(monitor, value, hl.get_window("address:" .. arg), false)
      elseif op == "pin" then
        if pins[value] then pins[value] = nil else pins[value] = stock.identities()[output] end
      elseif op == "reorder" then
        local dest = indexOf(list, arg)
        if not dest or pos == #list then return end
        table.remove(list, pos)
        table.insert(list, math.min(dest, #list), value)
      elseif op == "transfer" then transfer(output, value, arg)
      end
      if op == "pin" or op == "reorder" or op == "transfer" then savePins(stock.identities()) end
    end
    schedule()
  end
end

local function display(dir, move)
  local target = hl.get_monitor(dir)
  if not target then return end
  if move then
    send(target, target.active_workspace.id, hl.get_active_window(), true)
  else
    hl.dispatch(hl.dsp.focus({ monitor = target.name }))
  end
end

-- Give an adjacent tile priority. At an edge, navigate the display or the
-- vertical workspace stack instead of letting Hyprland wrap within the tile tree.
local function neighbor(win, dir)
  if not win or not win.workspace then return end
  local horizontal = dir == "l" or dir == "r"
  local axis, cross = horizontal and "x" or "y", horizontal and "y" or "x"
  local forward = dir == "r" or dir == "d"
  local best, distance
  for _, other in ipairs(win.workspace:get_windows()) do
    if other.address ~= win.address and not other.hidden and other.mapped then
      local gap = forward and other.at[axis] - win.at[axis] - win.size[axis]
        or win.at[axis] - other.at[axis] - other.size[axis]
      local offset = math.abs(other.at[cross] + other.size[cross]/2 - win.at[cross] - win.size[cross]/2)
      if gap >= -2 and offset < (other.size[cross] + win.size[cross])/2 then
        local score = gap + offset
        if not distance or score < distance then best, distance = other, score end
      end
    end
  end
  return best
end

local function direction(dir, move)
  local win = hl.get_active_window()
  local adjacent = neighbor(win, dir)
  if adjacent then
    if move then hl.dispatch(hl.dsp.window.swap({ direction = dir }))
    else hl.dispatch(hl.dsp.focus({ window = "address:" .. adjacent.address })) end
  elseif (dir == "l" or dir == "r") or (not move and hl.get_monitor(dir)) then
    display(dir, move)
  else
    M.action("step", nil, dir == "u" and -1 or 1, move and "follow" or nil)()
  end
end

local function bindings()
  local function bind(keys, label, action)
    o.rebind("SUPER + " .. keys, label, action)
  end
  for n = 1, 10 do
    local key = "code:" .. (n + 9)
    local slot = n % 10
    local label = slot == 0 and "last workspace" or "workspace " .. n
    bind(key, "Switch to " .. label, M.action("slot", nil, slot))
    bind("SHIFT + " .. key, "Move window to " .. label, M.action("slot", nil, slot, "follow"))
    bind("SHIFT + ALT + " .. key, "Send silently to " .. label, M.action("slot", nil, slot, "silent"))
  end
  for _, entry in ipairs({{"UP","K","u"}, {"DOWN","J","d"}, {"LEFT","H","l"}, {"RIGHT","L","r"}}) do
    local dir = entry[3]
    for i = 1, 2 do
      local key = entry[i]
      local where = entry[1]:lower()
      bind(key, "Focus " .. where, function() direction(dir, false) end)
      bind("SHIFT + " .. key, "Move window " .. where, function() direction(dir, true) end)
      bind("ALT + " .. key, "Focus display " .. where, function() display(dir, false) end)
      bind("SHIFT + ALT + " .. key, "Move window to display " .. where, function() display(dir, true) end)
      if dir == "u" or dir == "d" then
        local delta = dir == "u" and -1 or 1
        bind("CTRL + " .. key, "Workspace " .. where, M.action("step", nil, delta))
        bind("SHIFT + CTRL + " .. key, "Move window one workspace " .. where, M.action("step", nil, delta, "follow"))
      elseif i == 1 then
        hl.unbind("SUPER + SHIFT + CTRL + " .. key)
      end
    end
  end
  bind("W", "Workspaces overview", hl.dsp.event("stellar:toggle"))
  bind("Y", "Toggle tiling on this workspace", function()
    hl.exec_cmd("if [ \"$(omarchy-hyprland-workspace-layout-current)\" = floating ]; then omarchy-hyprland-workspace-layout-toggle dwindle; else omarchy-hyprland-workspace-layout-toggle floating; fi")
  end)
  -- Follow Omarchy's z-order convention so cycling also reveals floating windows.
  bind("TAB", "Next window", hl.dsp.window.cycle_next())
  o.bind("SUPER + TAB", "Reveal active window on top", hl.dsp.window.bring_to_top())
  bind("SHIFT + TAB", "Lower active window", hl.dsp.window.alter_zorder({ mode = "bottom" }))
  o.bind("SUPER + SHIFT + TAB", "Previous window", hl.dsp.window.cycle_next({ next = false }))
  bind("mouse_down", "Next workspace", M.action("step", nil, 1))
  bind("mouse_up", "Previous workspace", M.action("step", nil, -1))
end

function M.setup()
  restore()
  o.stellar = M
  -- Stock lifecycle hooks look up reconcile on this table at event time.
  -- Keep Omarchy's physical monitor identities but not its ten-slot allocator.
  stock.reconcile = function(added)
    if not added then return schedule() end
    hl.timer(function()
      local identity = stock.identities()[added]
      if not identity then return end
      for id, home in pairs(homes) do
        if home == identity then
          local ws = hl.get_workspace(id)
          if ws and ws.monitor and ws.monitor.name ~= added and ws.windows > 0 then
            hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = added }))
          end
        end
      end
      schedule()
    end, { type = "oneshot", timeout = 1 })
  end
  stock.focus = function(n, output) return M.action("slot", output, n == 10 and 0 or n) end
  stock.move_window = function(n, follow) return M.action("slot", nil, n == 10 and 0 or n, follow == false and "silent" or "follow") end
  for _, event in ipairs({"workspace.active", "workspace.created", "workspace.removed", "workspace.move_to_monitor",
      "window.open", "window.close", "window.destroy", "window.move_to_workspace", "window.pin", "monitor.layout_changed"}) do
    hl.on(event, schedule)
  end
  bindings()
  if omarchy_default_gestures ~= false then
    for _, dir in ipairs({"left", "right"}) do
      for fingers = 3, 4 do hl.gesture({ fingers = fingers, direction = dir, action = "unset" }) end
    end
    hl.gesture({ fingers = 4, direction = "down", action = "unset" })
    local up = hl.get_config("input.touchpad.natural_scroll") and 1 or -1
    hl.gesture({ fingers = 4, direction = "up", action = M.action("step", nil, up) })
    hl.gesture({ fingers = 4, direction = "down", action = M.action("step", nil, -up) })
  end
  hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "easeOutQuint", style = "slidevert" })
  schedule()
end
return M
