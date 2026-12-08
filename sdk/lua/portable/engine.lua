-- Portable Game Engine Core Primitives (LuaJIT 5.1 / LÖVE 11.5)
-- SceneManager, FixedTimestep (60Hz), Camera2D (trauma shake), AudioSynth, SaveStore

local Display = require("portable.display")
local Theme   = require("portable.theme")
local Input   = require("portable.input")

local Engine = {}

-- ---------------------------------------------------------------------------
-- Minimal UTF-8 JSON encode / decode (LuaJIT 5.1 safe)
-- ---------------------------------------------------------------------------
local Json = {}

local function escapeStr(s)
  return (s:gsub('[\\"\b\f\n\r\t]', {
    ["\\"] = "\\\\", ['"'] = '\\"', ["\b"] = "\\b", ["\f"] = "\\f",
    ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t"
  }))
end

function Json.encode(val)
  local t = type(val)
  if t == "nil" then return "null"
  elseif t == "boolean" then return val and "true" or "false"
  elseif t == "number" then return tostring(val)
  elseif t == "string" then return '"' .. escapeStr(val) .. '"'
  elseif t == "table" then
    local isArr = true
    local maxIdx = 0
    local count = 0
    for k, _ in pairs(val) do
      count = count + 1
      if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
        isArr = false
        break
      end
      if k > maxIdx then maxIdx = k end
    end
    if isArr and count > 0 and maxIdx == count then
      local out = {}
      for i = 1, count do out[i] = Json.encode(val[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    else
      local keys = {}
      for k in pairs(val) do keys[#keys + 1] = tostring(k) end
      table.sort(keys)
      local out = {}
      for _, k in ipairs(keys) do
        out[#out + 1] = '"' .. escapeStr(k) .. '":' .. Json.encode(val[k])
      end
      return "{" .. table.concat(out, ",") .. "}"
    end
  end
  return "null"
end

function Json.decode(str)
  if type(str) ~= "string" or #str == 0 then return nil, "empty" end
  local pos, len = 1, #str
  local function ws()
    while pos <= len do
      local c = string.sub(str, pos, pos)
      if c == " " or c == "\t" or c == "\r" or c == "\n" then pos = pos + 1 else break end
    end
  end
  local val
  local function parseStr()
    pos = pos + 1
    local out = {}
    while pos <= len do
      local c = string.sub(str, pos, pos)
      if c == '"' then pos = pos + 1; return table.concat(out)
      elseif c == "\\" then
        pos = pos + 1
        local e = string.sub(str, pos, pos)
        local map = { n = "\n", r = "\r", t = "\t", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
        out[#out + 1] = map[e] or e
        pos = pos + 1
      else
        out[#out + 1] = c
        pos = pos + 1
      end
    end
    return nil, "unterminated string"
  end
  local function parseNum()
    local s, e = string.find(str, "^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    if not s then return nil, "bad number" end
    pos = e + 1
    return tonumber(string.sub(str, s, e))
  end
  local function parseArr()
    pos = pos + 1; local arr = {}; ws()
    if string.sub(str, pos, pos) == "]" then pos = pos + 1; return arr end
    while pos <= len do
      local v, err = val(); if err then return nil, err end
      arr[#arr + 1] = v; ws()
      local ch = string.sub(str, pos, pos)
      if ch == "," then pos = pos + 1
      elseif ch == "]" then pos = pos + 1; return arr
      else return nil, "bad array" end
    end
    return nil, "unterminated array"
  end
  local function parseObj()
    pos = pos + 1; local obj = {}; ws()
    if string.sub(str, pos, pos) == "}" then pos = pos + 1; return obj end
    while pos <= len do
      ws(); if string.sub(str, pos, pos) ~= '"' then return nil, "bad key" end
      local k, ke = parseStr(); if ke then return nil, ke end
      ws(); if string.sub(str, pos, pos) ~= ":" then return nil, "expected :" end
      pos = pos + 1
      local v, ve = val(); if ve then return nil, ve end
      obj[k] = v; ws()
      local ch = string.sub(str, pos, pos)
      if ch == "," then pos = pos + 1
      elseif ch == "}" then pos = pos + 1; return obj
      else return nil, "bad object" end
    end
    return nil, "unterminated object"
  end
  val = function()
    ws()
    local c = string.sub(str, pos, pos)
    if c == '"' then return parseStr()
    elseif c == "{" then return parseObj()
    elseif c == "[" then return parseArr()
    elseif c == "t" and string.sub(str, pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif c == "f" and string.sub(str, pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif c == "n" and string.sub(str, pos, pos + 3) == "null" then pos = pos + 4; return nil
    elseif c == "-" or (c >= "0" and c <= "9") then return parseNum() end
    return nil, "unexpected char at " .. tostring(pos)
  end
  local ok, res, err = pcall(val)
  if not ok then return nil, tostring(res) end
  return res, err
end

Engine.Json = Json

-- ---------------------------------------------------------------------------
-- FixedTimestep (60Hz accumulator, capped at 5 catchup steps)
-- ---------------------------------------------------------------------------
local FixedTimestep = {}
FixedTimestep.__index = FixedTimestep

function FixedTimestep.new(hz)
  return setmetatable({
    step = 1 / (hz or 60),
    acc = 0,
    droppedSteps = 0,
    alpha = 0
  }, FixedTimestep)
end

function FixedTimestep:advance(dt, fn)
  self.acc = self.acc + math.min(dt, 0.25)
  local steps = 0
  while self.acc >= self.step and steps < 5 do
    fn(self.step)
    self.acc = self.acc - self.step
    steps = steps + 1
  end
  if self.acc >= self.step then
    local extra = math.floor(self.acc / self.step)
    self.droppedSteps = self.droppedSteps + extra
    self.acc = self.acc - extra * self.step
  end
  self.alpha = self.acc / self.step
  return steps
end

function FixedTimestep:reset()
  self.acc = 0
  self.alpha = 0
end

-- ---------------------------------------------------------------------------
-- Camera2D (zoom + trauma^2 screen shake)
-- ---------------------------------------------------------------------------
local Camera2D = {}
Camera2D.__index = Camera2D

function Camera2D.new()
  return setmetatable({
    x = 0, y = 0, zoom = 1,
    trauma = 0, shakeDecay = 2.2, maxOffset = 8,
    time = 0, reduceMotion = false
  }, Camera2D)
end

function Camera2D:addTrauma(amount)
  self.trauma = math.min(1, self.trauma + (amount or 0.25))
end

function Camera2D:update(dt)
  self.time = self.time + dt
  if self.trauma > 0 then
    self.trauma = math.max(0, self.trauma - self.shakeDecay * dt)
  end
end

function Camera2D:apply(viewW, viewH)
  local ox, oy = 0, 0
  if not self.reduceMotion and self.trauma > 0 then
    local shake = self.trauma * self.trauma * self.maxOffset
    ox = math.sin(self.time * 53.1) * shake
    oy = math.cos(self.time * 61.7) * shake
  end
  love.graphics.push()
  love.graphics.translate(math.floor(viewW * 0.5 + ox), math.floor(viewH * 0.5 + oy))
  love.graphics.scale(self.zoom, self.zoom)
  love.graphics.translate(-self.x, -self.y)
end

function Camera2D:clear()
  love.graphics.pop()
end

-- ---------------------------------------------------------------------------
-- AudioSynth: pure-Lua procedural chiptune SFX synthesizer (no .wav needed)
-- ---------------------------------------------------------------------------
local AudioSynth = {}
AudioSynth.__index = AudioSynth

function AudioSynth.new()
  local self = setmetatable({ presets = {}, muted = false }, AudioSynth)
  self:define("blip",    { wave = "square",   hz = 520, endHz = 620, seconds = 0.04, gain = 0.14 })
  self:define("confirm", { wave = "square",   hz = 440, endHz = 880, seconds = 0.08, gain = 0.16 })
  self:define("cancel",  { wave = "triangle", hz = 360, endHz = 180, seconds = 0.09, gain = 0.16 })
  self:define("jump",    { wave = "square",   hz = 260, endHz = 680, seconds = 0.11, gain = 0.16 })
  self:define("coin",    { wave = "square",   hz = 988, endHz = 1318, seconds = 0.12, gain = 0.16 })
  self:define("hit",     { wave = "noise",    hz = 180, endHz = 70,  seconds = 0.14, gain = 0.22 })
  return self
end

function AudioSynth:buildSoundData(spec)
  local rate = 22050
  local dur = spec.seconds or 0.08
  local samples = math.max(64, math.floor(rate * dur))
  local sd = love.sound.newSoundData(samples, rate, 16, 1)
  local phase = 0
  local hz0 = spec.hz or 440
  local hz1 = spec.endHz or hz0
  local gain = spec.gain or 0.18
  local wave = spec.wave or "square"
  local lfsr = 0xACE1

  for i = 0, samples - 1 do
    local u = i / samples
    local freq = hz0 + (hz1 - hz0) * u
    phase = phase + freq / rate
    local frac = phase - math.floor(phase)
    local env = 1.0
    if u < 0.08 then env = u / 0.08 end
    if u > 0.70 then env = math.max(0, (1 - u) / 0.30) end

    local v = 0
    if wave == "square" then
      v = frac < 0.5 and 1 or -1
    elseif wave == "triangle" then
      v = frac < 0.5 and (4 * frac - 1) or (3 - 4 * frac)
    elseif wave == "sine" then
      v = math.sin(frac * 2 * math.pi)
    elseif wave == "noise" then
      lfsr = (lfsr * 1103515245 + 12345) % 65536
      v = (lfsr / 32768) - 1
    end
    sd:setSample(i, math.max(-1, math.min(1, v * gain * env)))
  end
  return sd
end

function AudioSynth:define(name, spec)
  local ok, sd = pcall(function() return self:buildSoundData(spec) end)
  self.presets[name] = { spec = spec, soundData = ok and sd or nil }
end

function AudioSynth:play(name)
  if self.muted then return false end
  local item = self.presets[name]
  if not item or not item.soundData then return false end
  local ok = pcall(function()
    local src = love.audio.newSource(item.soundData, "static")
    src:play()
  end)
  return ok
end

-- ---------------------------------------------------------------------------
-- SaveStore: A/B dual-slot JSON persistence with simple checksum
-- ---------------------------------------------------------------------------
local SaveStore = {}
SaveStore.__index = SaveStore

local function fnv1a32(str)
  local h = 2166136261
  for i = 1, #str do
    h = (h * 16777619 + string.byte(str, i)) % 4294967296
  end
  return string.format("%08x", h)
end

function SaveStore.new()
  return setmetatable({}, SaveStore)
end

function SaveStore:write(slot, payload)
  local rawPayload = Json.encode(payload)
  local prev = self:readMeta(slot)
  local rev = (prev and prev.rev or 0) + 1
  local ab = (rev % 2 == 0) and "b" or "a"
  local envelope = Json.encode({
    format = 1,
    rev = rev,
    checksum = fnv1a32(rawPayload),
    payload = payload
  })
  local fname = string.format("save_%s_%s.json", slot, ab)
  local ok = pcall(function() love.filesystem.write(fname, envelope) end)
  return ok, rev
end

function SaveStore:readMeta(slot)
  local best = nil
  for _, ab in ipairs({ "a", "b" }) do
    local fname = string.format("save_%s_%s.json", slot, ab)
    if love.filesystem.getInfo(fname) then
      local raw = love.filesystem.read(fname)
      local doc = raw and Json.decode(raw)
      if doc and type(doc.payload) == "table" and doc.checksum == fnv1a32(Json.encode(doc.payload)) then
        if not best or (doc.rev or 0) > (best.rev or 0) then
          best = doc
        end
      end
    end
  end
  return best
end

function SaveStore:read(slot)
  local meta = self:readMeta(slot)
  return meta and meta.payload or nil
end

-- ---------------------------------------------------------------------------
-- SceneManager
-- ---------------------------------------------------------------------------
local SceneManager = {}
SceneManager.__index = SceneManager

function SceneManager.new(engine)
  return setmetatable({ engine = engine, stack = {}, pending = {} }, SceneManager)
end

function SceneManager:push(scene)
  self.pending[#self.pending + 1] = { op = "push", scene = scene }
end

function SceneManager:replace(scene)
  self.pending[#self.pending + 1] = { op = "replace", scene = scene }
end

function SceneManager:pop()
  self.pending[#self.pending + 1] = { op = "pop" }
end

function SceneManager:flush()
  for _, item in ipairs(self.pending) do
    local top = self.stack[#self.stack]
    if item.op == "push" then
      if top and top.pause then top:pause() end
      self.stack[#self.stack + 1] = item.scene
      if item.scene.enter then item.scene:enter(self.engine) end
    elseif item.op == "replace" then
      if top and top.leave then top:leave() end
      self.stack[#self.stack] = item.scene
      if item.scene.enter then item.scene:enter(self.engine) end
    elseif item.op == "pop" and #self.stack > 0 then
      if top and top.leave then top:leave() end
      table.remove(self.stack)
      local nextTop = self.stack[#self.stack]
      if nextTop and nextTop.resume then nextTop:resume() end
    end
  end
  self.pending = {}
end

function SceneManager:current()
  return self.stack[#self.stack]
end

-- ---------------------------------------------------------------------------
-- Engine barrel constructor
-- ---------------------------------------------------------------------------
function Engine.new(opts)
  opts = opts or {}
  if opts.identity and love and love.filesystem then
    pcall(function() love.filesystem.setIdentity(opts.identity) end)
  end
  Theme.loadSaved()
  local self = {
    display = Display.new(opts),
    theme = Theme,
    input = Input.new({ onExitChord = opts.onExitChord or function() love.event.quit(0) end }),
    timestep = FixedTimestep.new(opts.hz or 60),
    camera = Camera2D.new(),
    audio = AudioSynth.new(),
    saves = SaveStore.new(),
    focused = true
  }
  self.scenes = SceneManager.new(self)
  return setmetatable(self, { __index = Engine })
end

function Engine:update(dt)
  self.input:beginFrame(dt)
  self.camera:update(dt)
  self.scenes:flush()
  local cur = self.scenes:current()
  if cur and cur.update then cur:update(dt, self) end
  self.timestep:advance(dt, function(fixedDt)
    if cur and cur.fixedUpdate then cur:fixedUpdate(fixedDt, self) end
  end)
  self.input:endFrame()
end

function Engine:draw()
  local d = self.display
  local layout = d.layout
  if not layout then return end
  local cur = self.scenes:current()

  -- 1. Optional Pixel World pass (integer scaled onto viewportCanvas)
  if cur and cur.drawWorld then
    d:beginWorld()
    love.graphics.clear(Theme.color("bg"))
    self.camera:apply(d.worldMetrics.vw, d.worldMetrics.vh)
    cur:drawWorld(d.worldMetrics, self)
    self.camera:clear()
    love.graphics.setCanvas(d.viewportCanvas)
    love.graphics.clear(Theme.color("bg"))
    d:compositeWorld()
  else
    love.graphics.setCanvas(d.viewportCanvas)
    love.graphics.clear(Theme.color("bg"))
  end

  -- 2. Native Reflow UI pass (in logical unit coordinates)
  d:beginUI()
  if cur and cur.drawUI then
    cur:drawUI(layout, self)
  end
  d:endUI()

  -- 3. Present onto host window
  love.graphics.clear(0, 0, 0, 1)
  d:present()
end

function Engine:setFocused(active)
  self.focused = active
  if not active then
    self.input:clearFocusLoss()
    self.timestep:reset()
  end
end

return Engine
