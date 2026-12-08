-- Portable Handheld Display & Adaptive Layout Engine (LuaJIT 5.1 / LÖVE 11.5)
-- Supports 3:2 (480x320), 4:3 (640x480 / 960x720), 1:1 (720x720), 16:9 (1280x720 / 1920x1080)

local Display = {}
Display.__index = Display

Display.PRESETS = {
  { id = "native",  label = "Window Native",        w = 0,    h = 0,   ratio = "Auto" },
  { id = "rg351p",  label = "RG351P (480x320)",     w = 480,  h = 320, ratio = "3:2"  },
  { id = "rg406h",  label = "RG406H (960x720)",     w = 960,  h = 720, ratio = "4:3"  },
  { id = "rgcube",  label = "RG Cube (720x720)",    w = 720,  h = 720, ratio = "1:1"  },
  { id = "rg556",   label = "RG556 HD (1280x720)",  w = 1280, h = 720, ratio = "16:9" }
}

function Display.measure(w, h, inset)
  if w <= 0 or h <= 0 then return nil end
  inset = inset or { left = 0, top = 0, right = 0, bottom = 0 }
  local short = math.min(w, h)
  local unit = short / 360
  local pad = math.ceil(short * 0.05)
  local left = math.max(pad, inset.left or 0)
  local right = math.max(pad, inset.right or 0)
  local top = math.max(pad, inset.top or 0)
  local bottom = math.max(pad, inset.bottom or 0)
  local a = w / h
  local aspect = a < 1.20 and "square" or (a < 1.60 and "classic" or "wide")
  return {
    pxW = w,
    pxH = h,
    short = short,
    unit = unit,
    aspect = aspect,
    ratioText = string.format("%.2f:1", a),
    width = w / unit,
    height = h / unit,
    safeRect = {
      x = left / unit,
      y = top / unit,
      w = math.max(0, w - left - right) / unit,
      h = math.max(0, h - top - bottom) / unit
    }
  }
end

function Display.columnsForAspect(layout, minCard, gap)
  local caps = { square = 1, classic = 2, wide = 3 }
  local cap = caps[layout.aspect] or 2
  minCard = minCard or 160
  gap = gap or 12
  local fit = math.floor((layout.safeRect.w + gap) / (minCard + gap))
  return math.max(1, math.min(cap, fit))
end

function Display.worldCanvasMetrics(w, h, targetShort)
  targetShort = targetShort or 160
  local short = math.min(w, h)
  local k = math.max(1, math.floor(short / targetShort))
  local vw = math.max(64, math.floor(w / k))
  local vh = math.max(64, math.floor(h / k))
  local ox = math.floor((w - vw * k) / 2)
  local oy = math.floor((h - vh * k) / 2)
  return { scale = k, vw = vw, vh = vh, ox = ox, oy = oy }
end

function Display.new(opts)
  opts = opts or {}
  local self = setmetatable({
    presetIdx = 1,
    inset = opts.inset or { left = 0, top = 0, right = 0, bottom = 0 },
    targetShort = opts.targetShort or 160,
    layout = nil,
    worldMetrics = nil,
    viewportCanvas = nil,
    worldCanvas = nil,
    screenRect = { x = 0, y = 0, scale = 1, w = 480, h = 320 }
  }, Display)
  self:invalidate()
  return self
end

function Display:getPreset()
  return Display.PRESETS[self.presetIdx]
end

function Display:setPreset(idOrIndex)
  if type(idOrIndex) == "number" then
    self.presetIdx = ((idOrIndex - 1) % #Display.PRESETS) + 1
  else
    for i, p in ipairs(Display.PRESETS) do
      if p.id == idOrIndex then
        self.presetIdx = i
        break
      end
    end
  end
  self:invalidate()
  return self:getPreset()
end

function Display:nextPreset()
  self.presetIdx = (self.presetIdx % #Display.PRESETS) + 1
  self:invalidate()
  return self:getPreset()
end

function Display:invalidate()
  local winW, winH = love.graphics.getDimensions()
  local preset = self:getPreset()
  local w, h = winW, winH
  if preset.w > 0 and preset.h > 0 then
    w, h = preset.w, preset.h
  end

  self.layout = Display.measure(w, h, self.inset)
  self.worldMetrics = Display.worldCanvasMetrics(w, h, self.targetShort)

  if not self.viewportCanvas or self.viewportCanvas:getWidth() ~= w or self.viewportCanvas:getHeight() ~= h then
    self.viewportCanvas = love.graphics.newCanvas(w, h, { dpiscale = 1 })
    self.viewportCanvas:setFilter("nearest", "nearest")
  end
  local wm = self.worldMetrics
  if not self.worldCanvas or self.worldCanvas:getWidth() ~= wm.vw or self.worldCanvas:getHeight() ~= wm.vh then
    self.worldCanvas = love.graphics.newCanvas(wm.vw, wm.vh, { dpiscale = 1 })
    self.worldCanvas:setFilter("nearest", "nearest")
  end

  local fitScale = math.min(winW / w, winH / h)
  if fitScale >= 1 then
    local intS = math.floor(fitScale)
    if winW == w * intS and winH == h * intS then fitScale = intS end
  end
  self.screenRect = {
    w = w,
    h = h,
    scale = fitScale,
    x = math.floor((winW - w * fitScale) / 2),
    y = math.floor((winH - h * fitScale) / 2)
  }
end

function Display:beginWorld()
  love.graphics.setCanvas(self.worldCanvas)
end

function Display:endWorld()
  love.graphics.setCanvas(self.viewportCanvas)
end

function Display:beginUI()
  love.graphics.setCanvas(self.viewportCanvas)
  love.graphics.push()
  love.graphics.scale(self.layout.unit, self.layout.unit)
end

function Display:endUI()
  love.graphics.pop()
  love.graphics.setCanvas()
end

function Display:compositeWorld()
  local wm = self.worldMetrics
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.worldCanvas, wm.ox, wm.oy, 0, wm.scale, wm.scale)
end

function Display:present()
  local sr = self.screenRect
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.viewportCanvas, sr.x, sr.y, 0, sr.scale, sr.scale)
end

return Display
