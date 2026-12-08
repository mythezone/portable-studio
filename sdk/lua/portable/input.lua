-- Portable Three-Layer Handheld Input Engine (LuaJIT 5.1 / LÖVE 11.5)
-- Physical Positions -> Logical Context Actions -> Device Glyph Sets (Xbox/NS/PS/KBD)
-- Features: runtime rebinding, radial stick calibration, DAS/ARR repeat,
--           120ms action buffering, and SELECT+START 800ms system chord.

local Input = {}
Input.__index = Input

Input.PHYSICAL = {
  "south", "east", "west", "north",
  "up", "down", "left", "right",
  "l1", "r1", "l2", "r2", "l3", "r3",
  "select", "start"
}

Input.GLYPHS = {
  xbox = {
    south = "A", east = "B", west = "X", north = "Y",
    up = "UP", down = "DN", left = "LT", right = "RT",
    l1 = "LB", r1 = "RB", l2 = "LT", r2 = "RT",
    l3 = "LS", r3 = "RS", select = "VIEW", start = "MENU"
  },
  ns = {
    south = "B", east = "A", west = "Y", north = "X",
    up = "UP", down = "DN", left = "LT", right = "RT",
    l1 = "L", r1 = "R", l2 = "ZL", r2 = "ZR",
    l3 = "LS", r3 = "RS", select = "-", start = "+"
  },
  ps = {
    south = "X", east = "O", west = "SQ", north = "TR",
    up = "UP", down = "DN", left = "LT", right = "RT",
    l1 = "L1", r1 = "R1", l2 = "L2", r2 = "R2",
    l3 = "L3", r3 = "R3", select = "SHARE", start = "OPT"
  },
  kbd = {
    south = "Z", east = "X", west = "C", north = "V",
    up = "UP", down = "DN", left = "LT", right = "RT",
    l1 = "Q", r1 = "E", l2 = "1", r2 = "3",
    l3 = "F", r3 = "G", select = "TAB", start = "RET"
  }
}

local KEYBOARD_TO_PHYSICAL = {
  z = "south", ["return"] = "south", space = "south",
  x = "east", backspace = "east",
  c = "west",
  v = "north",
  up = "up", w = "up",
  down = "down", s = "down",
  left = "left", a = "left",
  right = "right", d = "right",
  ["["] = "l1", q = "l1",
  ["]"] = "r1", e = "r1",
  ["1"] = "l2", ["3"] = "r2",
  f = "l3", g = "r3",
  tab = "select",
  p = "start", m = "start"
}

local SDL_TO_PHYSICAL = {
  a = "south", b = "east", x = "west", y = "north",
  dpup = "up", dpdown = "down", dpleft = "left", dpright = "right",
  leftshoulder = "l1", rightshoulder = "r1",
  leftstick = "l3", rightstick = "r3",
  back = "select", start = "start"
}

function Input.defaultBindings()
  return {
    ui = {
      confirm  = "south",
      cancel   = "east",
      alt      = "west",
      inspect  = "north",
      prev_tab = "l1",
      next_tab = "r1",
      menu     = "start",
      select   = "select"
    },
    game = {
      jump   = "south",
      dash   = "east",
      action = "west",
      alt    = "north",
      prev   = "l1",
      next   = "r1",
      menu   = "start"
    }
  }
end

function Input.new(opts)
  opts = opts or {}
  local self = setmetatable({
    context = opts.context or "ui",
    glyphSet = opts.glyphSet or "xbox",
    bindings = Input.defaultBindings(),
    deadzone = opts.deadzone or 0.16,
    gamma = opts.gamma or 1.5,
    das = opts.das or 0.240,
    arr = opts.arr or 0.075,
    bufferWindow = opts.bufferWindow or 0.120,
    chordThreshold = opts.chordThreshold or 0.800,
    now = 0,
    physDown = {},
    physPressed = {},
    physReleased = {},
    rawAxes = { lx = 0, ly = 0, rx = 0, ry = 0, lt = 0, rt = 0 },
    axes = { lx = 0, ly = 0, rx = 0, ry = 0, lt = 0, rt = 0 },
    navRepeat = {},
    navEvents = {},
    actionBuffer = {},
    chordTimer = 0,
    chordFired = false,
    onExitChord = opts.onExitChord,
    listeners = {}
  }, Input)
  return self
end

function Input:setContext(ctx)
  if self.context ~= ctx then
    self.context = ctx
    self.actionBuffer = {}
  end
end

function Input:setGlyphSet(setId)
  if Input.GLYPHS[setId] then
    self.glyphSet = setId
    return true
  end
  return false
end

function Input:nextGlyphSet()
  local order = { "xbox", "ns", "ps", "kbd" }
  for i, id in ipairs(order) do
    if id == self.glyphSet then
      self.glyphSet = order[(i % #order) + 1]
      return self.glyphSet
    end
  end
  self.glyphSet = "xbox"
  return self.glyphSet
end

function Input:glyphForPhysical(phys)
  local tbl = Input.GLYPHS[self.glyphSet] or Input.GLYPHS.xbox
  return tbl[phys] or string.upper(tostring(phys))
end

function Input:glyph(action, ctx)
  local map = self.bindings[ctx or self.context] or self.bindings.ui
  local phys = map[action]
  if not phys then return "?" end
  return self:glyphForPhysical(phys), phys
end

function Input:rebind(context, action, physical, allowSwap)
  local map = self.bindings[context]
  if not map then return false, "invalid_context" end
  local oldPhys = map[action]
  for otherAction, p in pairs(map) do
    if otherAction ~= action and p == physical then
      if allowSwap and oldPhys then
        map[otherAction] = oldPhys
        map[action] = physical
        return true, otherAction
      end
      return false, otherAction
    end
  end
  map[action] = physical
  return true
end

function Input:resetDefaults()
  self.bindings = Input.defaultBindings()
  self.deadzone = 0.16
end

function Input:calibrateStick(x, y)
  local r = math.sqrt(x * x + y * y)
  if r <= self.deadzone or r <= 1e-6 then
    return 0, 0
  end
  local norm = math.min(1, math.max(0, (r - self.deadzone) / (1 - self.deadzone)))
  local mag = math.pow(norm, self.gamma)
  return (x / r) * mag, (y / r) * mag
end

function Input:_emitPhysical(phys, isDown)
  if isDown then
    if not self.physDown[phys] then
      self.physDown[phys] = true
      self.physPressed[phys] = true
      -- Buffer matched logical actions
      local map = self.bindings[self.context]
      if map then
        for act, boundPhys in pairs(map) do
          if boundPhys == phys then
            self.actionBuffer[act] = self.now
          end
        end
      end
      for _, fn in ipairs(self.listeners) do
        fn("button", phys, true)
      end
    end
  else
    if self.physDown[phys] then
      self.physDown[phys] = nil
      self.physReleased[phys] = true
      for _, fn in ipairs(self.listeners) do
        fn("button", phys, false)
      end
    end
  end
end

function Input:button(_, sdlButton, isDown)
  local phys = SDL_TO_PHYSICAL[sdlButton]
  if phys then self:_emitPhysical(phys, isDown) end
end

function Input:key(keyOrScan, isDown)
  local phys = KEYBOARD_TO_PHYSICAL[keyOrScan]
  if phys then self:_emitPhysical(phys, isDown) end
end

function Input:axis(_, sdlAxis, value)
  if sdlAxis == "leftx" then self.rawAxes.lx = value
  elseif sdlAxis == "lefty" then self.rawAxes.ly = value
  elseif sdlAxis == "rightx" then self.rawAxes.rx = value
  elseif sdlAxis == "righty" then self.rawAxes.ry = value
  elseif sdlAxis == "triggerleft" then
    self.rawAxes.lt = value
    if value >= 0.60 then self:_emitPhysical("l2", true)
    elseif value <= 0.45 then self:_emitPhysical("l2", false) end
  elseif sdlAxis == "triggerright" then
    self.rawAxes.rt = value
    if value >= 0.60 then self:_emitPhysical("r2", true)
    elseif value <= 0.45 then self:_emitPhysical("r2", false) end
  end
end

function Input:pollJoysticks()
  local pads = love and love.joystick and love.joystick.getJoysticks() or {}
  if #pads > 0 then
    local js = pads[1]
    self.rawAxes.lx = js:getGamepadAxis("leftx") or 0
    self.rawAxes.ly = js:getGamepadAxis("lefty") or 0
    self.rawAxes.rx = js:getGamepadAxis("rightx") or 0
    self.rawAxes.ry = js:getGamepadAxis("righty") or 0
    self:axis(js, "triggerleft", js:getGamepadAxis("triggerleft") or 0)
    self:axis(js, "triggerright", js:getGamepadAxis("triggerright") or 0)
  end
  self.axes.lx, self.axes.ly = self:calibrateStick(self.rawAxes.lx, self.rawAxes.ly)
  self.axes.rx, self.axes.ry = self:calibrateStick(self.rawAxes.rx, self.rawAxes.ry)
  self.axes.lt = self.rawAxes.lt
  self.axes.rt = self.rawAxes.rt
end

function Input:beginFrame(dt)
  self.now = self.now + dt
  self:pollJoysticks()
  self.navEvents = {}

  -- Directional repeat (D-Pad + left analog stick)
  local dirActive = {
    up    = self.physDown["up"]    or self.axes.ly < -0.55,
    down  = self.physDown["down"]  or self.axes.ly > 0.55,
    left  = self.physDown["left"]  or self.axes.lx < -0.55,
    right = self.physDown["right"] or self.axes.lx > 0.55
  }

  for _, dir in ipairs({ "up", "down", "left", "right" }) do
    if dirActive[dir] then
      local st = self.navRepeat[dir]
      if not st then
        self.navRepeat[dir] = { elapsed = 0, repeating = false }
        self.navEvents[#self.navEvents + 1] = dir
      else
        st.elapsed = st.elapsed + dt
        if not st.repeating and st.elapsed >= self.das then
          st.repeating = true
          st.elapsed = st.elapsed - self.das
          self.navEvents[#self.navEvents + 1] = dir
        elseif st.repeating and st.elapsed >= self.arr then
          st.elapsed = st.elapsed - self.arr
          self.navEvents[#self.navEvents + 1] = dir
        end
      end
    else
      self.navRepeat[dir] = nil
    end
  end

  -- SELECT + START 800ms system chord
  if self.physDown["select"] and self.physDown["start"] then
    self.chordTimer = self.chordTimer + dt
    if not self.chordFired and self.chordTimer >= self.chordThreshold then
      self.chordFired = true
      if self.onExitChord then self.onExitChord() end
    end
  else
    self.chordTimer = 0
    self.chordFired = false
  end
end

function Input:endFrame()
  self.physPressed = {}
  self.physReleased = {}
end

function Input:consume(action, ctx)
  ctx = ctx or self.context
  local map = self.bindings[ctx]
  local phys = map and map[action]
  if not phys then return false end

  local ts = self.actionBuffer[action]
  if ts and (self.now - ts) <= self.bufferWindow then
    self.actionBuffer[action] = nil
    return true
  end
  if self.physPressed[phys] then
    self.physPressed[phys] = nil
    return true
  end
  return false
end

function Input:isDown(action, ctx)
  local map = self.bindings[ctx or self.context]
  local phys = map and map[action]
  return phys and (self.physDown[phys] == true) or false
end

function Input:snapshot()
  local btns = {}
  for _, p in ipairs(Input.PHYSICAL) do
    if self.physDown[p] then btns[#btns + 1] = p end
  end
  return {
    t = self.now,
    buttons = btns,
    axes = { self.axes.lx, self.axes.ly, self.axes.rx, self.axes.ry },
    triggers = { self.axes.lt, self.axes.rt }
  }
end

function Input:subscribe(fn)
  self.listeners[#self.listeners + 1] = fn
  return function()
    for i = #self.listeners, 1, -1 do
      if self.listeners[i] == fn then table.remove(self.listeners, i) end
    end
  end
end

function Input:clearFocusLoss()
  self.physDown = {}
  self.physPressed = {}
  self.physReleased = {}
  self.navRepeat = {}
  self.actionBuffer = {}
  self.chordTimer = 0
  self.chordFired = false
end

return Input
