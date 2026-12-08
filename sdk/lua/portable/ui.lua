-- Portable Gamepad-First Adaptive UI Widgets (LuaJIT 5.1 / LÖVE 11.5)
-- Pure ASCII labels, WCAG contrast focus ring + leading color bar, safe-zone aware.

local Theme = require("portable.theme")

local UI = {}

-- ---------------------------------------------------------------------------
-- Font cache in logical units (shortSide / 360 scale)
-- ---------------------------------------------------------------------------
local fonts = {}
function UI.font(px)
  local key = math.max(10, math.floor(px or 16))
  if not fonts[key] then
    fonts[key] = love.graphics.newFont(key)
  end
  return fonts[key]
end

-- ---------------------------------------------------------------------------
-- FocusGrid: spatial + explicit directional focus navigation across layouts
-- ---------------------------------------------------------------------------
local FocusGrid = {}
FocusGrid.__index = FocusGrid

function FocusGrid.new()
  return setmetatable({
    nodes = {},
    order = {},
    focusedId = nil
  }, FocusGrid)
end

function FocusGrid:clear()
  self.nodes = {}
  self.order = {}
end

function FocusGrid:register(node)
  -- node: { id, x, y, w, h, enabled?, neighbors? }
  if not node or not node.id then return end
  if node.enabled == false then return end
  self.nodes[node.id] = node
  self.order[#self.order + 1] = node.id
  if not self.focusedId or not self.nodes[self.focusedId] then
    self.focusedId = node.id
  end
end

function FocusGrid:ensureValid()
  if self.focusedId and self.nodes[self.focusedId] then
    return self.focusedId
  end
  self.focusedId = self.order[1]
  return self.focusedId
end

function FocusGrid:move(dir)
  local curId = self:ensureValid()
  if not curId then return nil end
  local cur = self.nodes[curId]
  if cur.neighbors and cur.neighbors[dir] and self.nodes[cur.neighbors[dir]] then
    self.focusedId = cur.neighbors[dir]
    return self.focusedId
  end

  local cx = cur.x + cur.w * 0.5
  local cy = cur.y + cur.h * 0.5
  local bestId, bestScore = nil, 1e12

  for _, id in ipairs(self.order) do
    if id ~= curId then
      local n = self.nodes[id]
      local nx = n.x + n.w * 0.5
      local ny = n.y + n.h * 0.5
      local dx, dy = nx - cx, ny - cy
      local fwd, lat, overlap = 0, 0, false

      if dir == "right" then
        fwd = dx; lat = math.abs(dy)
        overlap = not (n.y + n.h < cur.y or n.y > cur.y + cur.h)
      elseif dir == "left" then
        fwd = -dx; lat = math.abs(dy)
        overlap = not (n.y + n.h < cur.y or n.y > cur.y + cur.h)
      elseif dir == "down" then
        fwd = dy; lat = math.abs(dx)
        overlap = not (n.x + n.w < cur.x or n.x > cur.x + cur.w)
      elseif dir == "up" then
        fwd = -dy; lat = math.abs(dx)
        overlap = not (n.x + n.w < cur.x or n.x > cur.x + cur.w)
      end

      if fwd > 2 then
        local score = fwd + lat * (overlap and 1.2 or 3.2)
        if score < bestScore then
          bestScore = score
          bestId = id
        end
      end
    end
  end

  if bestId then
    self.focusedId = bestId
  end
  return self.focusedId
end

function FocusGrid:isFocused(id)
  return self.focusedId == id
end

UI.FocusGrid = FocusGrid

-- ---------------------------------------------------------------------------
-- Drawing helpers (Dual cue: 2px focus ring + 4px leading bar)
-- ---------------------------------------------------------------------------
function UI.drawFocusChrome(x, y, w, h, focused)
  if not focused then return end
  Theme.setColor("focus")
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", x - 2, y - 2, w + 4, h + 4, 4, 4)
  love.graphics.rectangle("fill", x + 2, y + 4, 4, math.max(8, h - 8), 2, 2)
  love.graphics.setLineWidth(1)
end

function UI.drawTabBar(tabs, activeIdx, safeRect, input)
  local x, y, w = safeRect.x, safeRect.y, safeRect.w
  local h = 26
  Theme.setColor("surface")
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 4, 4)

  local prevG = input and input:glyph("prev_tab", "ui") or "L1"
  local nextG = input and input:glyph("next_tab", "ui") or "R1"
  love.graphics.setFont(UI.font(12))
  Theme.setColor("muted")
  love.graphics.print("[" .. prevG .. "]", x + 6, y + 6)
  love.graphics.printf("[" .. nextG .. "]", x, y + 6, w - 6, "right")

  local innerX = x + 36
  local innerW = math.max(80, w - 72)
  local tabW = innerW / #tabs
  for i, label in ipairs(tabs) do
    local tx = innerX + (i - 1) * tabW
    if i == activeIdx then
      Theme.setColor("primary")
      love.graphics.rectangle("fill", tx + 2, y + 3, tabW - 4, h - 6, 3, 3)
      Theme.setColor("onPrimary")
    else
      Theme.setColor("muted")
    end
    love.graphics.printf(label, tx + 2, y + 6, tabW - 4, "center")
  end
  return h
end

function UI.drawCard(x, y, w, h, opts)
  opts = opts or {}
  Theme.setColor(opts.focused and "panel" or "surface")
  love.graphics.rectangle("fill", x, y, w, h, 5, 5)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 5, 5)
  UI.drawFocusChrome(x, y, w, h, opts.focused)

  local padL = opts.focused and 12 or 8
  if opts.badgeColor then
    Theme.setColor(opts.badgeColor)
    love.graphics.rectangle("fill", x + padL, y + 8, 6, 12, 2, 2)
    padL = padL + 10
  end
  if opts.title then
    love.graphics.setFont(UI.font(14))
    Theme.setColor(opts.focused and "primary" or "text")
    love.graphics.printf(opts.title, x + padL, y + 6, w - padL - 8, "left")
  end
  if opts.subtitle then
    love.graphics.setFont(UI.font(11))
    Theme.setColor("muted")
    love.graphics.printf(opts.subtitle, x + padL, y + 25, w - padL - 8, "left")
  end
end

function UI.drawToggle(x, y, w, h, label, value, focused)
  Theme.setColor(focused and "panel" or "surface")
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 4, 4)
  UI.drawFocusChrome(x, y, w, h, focused)

  love.graphics.setFont(UI.font(13))
  Theme.setColor("text")
  love.graphics.print(label, x + 12, y + math.floor((h - 14) / 2))

  local pillW, pillH = 44, 18
  local px = x + w - pillW - 10
  local py = y + math.floor((h - pillH) / 2)
  Theme.setColor(value and "ok" or "border")
  love.graphics.rectangle("fill", px, py, pillW, pillH, 9, 9)
  Theme.setColor("onPrimary")
  love.graphics.setFont(UI.font(11))
  love.graphics.printf(value and "ON" or "OFF", px, py + 2, pillW, "center")
end

function UI.drawSlider(x, y, w, h, label, value, minV, maxV, focused, editing)
  Theme.setColor(focused and "panel" or "surface")
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  Theme.setColor(editing and "accent" or "border")
  love.graphics.rectangle("line", x, y, w, h, 4, 4)
  UI.drawFocusChrome(x, y, w, h, focused)

  local pct = math.max(0, math.min(1, (value - minV) / math.max(1e-6, maxV - minV)))
  love.graphics.setFont(UI.font(12))
  Theme.setColor("text")
  love.graphics.print(string.format("%s: %.2f%s", label, value, editing and " <EDIT>" or ""), x + 12, y + 6)

  local bx, by, bw, bh = x + 12, y + h - 12, w - 24, 6
  Theme.setColor("bg")
  love.graphics.rectangle("fill", bx, by, bw, bh, 3, 3)
  Theme.setColor(editing and "accent" or "primary")
  love.graphics.rectangle("fill", bx, by, math.floor(bw * pct), bh, 3, 3)
end

function UI.drawStatusBar(safeRect, textLeft, textRight)
  local x = safeRect.x
  local h = 22
  local y = safeRect.y + safeRect.h - h
  local w = safeRect.w
  Theme.setColor("surface")
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 4, 4)
  love.graphics.setFont(UI.font(11))
  Theme.setColor("text")
  love.graphics.print(textLeft or "", x + 8, y + 4)
  if textRight then
    Theme.setColor("muted")
    love.graphics.printf(textRight, x + 8, y + 4, w - 16, "right")
  end
  return h
end

-- ---------------------------------------------------------------------------
-- Toast queue (non-focus-stealing safe-zone notifications)
-- ---------------------------------------------------------------------------
local Toast = {}
Toast.__index = Toast

function Toast.new()
  return setmetatable({ items = {} }, Toast)
end

function Toast:push(msg, kind, ttl)
  kind = kind or "ok"
  ttl = ttl or 2.2
  local top = self.items[#self.items]
  if top and top.msg == msg then
    top.ttl = ttl
    return
  end
  self.items[#self.items + 1] = { msg = msg, kind = kind, ttl = ttl }
end

function Toast:update(dt)
  for i = #self.items, 1, -1 do
    self.items[i].ttl = self.items[i].ttl - dt
    if self.items[i].ttl <= 0 then
      table.remove(self.items, i)
    end
  end
end

function Toast:draw(safeRect)
  if #self.items == 0 then return end
  local cur = self.items[#self.items]
  local w = math.min(safeRect.w * 0.72, 320)
  local h = 24
  local x = safeRect.x + (safeRect.w - w) * 0.5
  local y = safeRect.y + safeRect.h - 52
  Theme.setColor("panel")
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  Theme.setColor(cur.kind)
  love.graphics.rectangle("fill", x + 3, y + 4, 4, h - 8, 2, 2)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 4, 4)
  love.graphics.setFont(UI.font(12))
  Theme.setColor("text")
  love.graphics.printf(cur.msg, x + 12, y + 5, w - 18, "left")
end

UI.Toast = Toast

-- ---------------------------------------------------------------------------
-- Modal dialog (traps focus; defaults danger action focus to Cancel)
-- ---------------------------------------------------------------------------
local Modal = {}
Modal.__index = Modal

function Modal.new()
  return setmetatable({ active = nil }, Modal)
end

function Modal:open(opts)
  self.active = {
    title = opts.title or "Confirm",
    body = opts.body or "",
    confirmLabel = opts.confirmLabel or "OK",
    cancelLabel = opts.cancelLabel or "Cancel",
    selected = opts.danger and 2 or 1,
    onConfirm = opts.onConfirm,
    onCancel = opts.onCancel
  }
end

function Modal:isOpen()
  return self.active ~= nil
end

function Modal:update(input)
  if not self.active then return false end
  for _, dir in ipairs(input.navEvents) do
    if dir == "left" or dir == "right" or dir == "up" or dir == "down" then
      self.active.selected = (self.active.selected == 1) and 2 or 1
    end
  end
  if input:consume("confirm", "ui") then
    local act = self.active
    self.active = nil
    if act.selected == 1 and act.onConfirm then act.onConfirm()
    elseif act.selected == 2 and act.onCancel then act.onCancel() end
  elseif input:consume("cancel", "ui") then
    local act = self.active
    self.active = nil
    if act.onCancel then act.onCancel() end
  end
  return true
end

function Modal:draw(layout)
  if not self.active then return end
  love.graphics.setColor(0, 0, 0, 0.72)
  love.graphics.rectangle("fill", 0, 0, layout.width, layout.height)

  local w = math.min(layout.safeRect.w * 0.86, 360)
  local h = 136
  local x = layout.safeRect.x + (layout.safeRect.w - w) * 0.5
  local y = layout.safeRect.y + (layout.safeRect.h - h) * 0.5
  Theme.setColor("panel")
  love.graphics.rectangle("fill", x, y, w, h, 6, 6)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 6, 6)

  love.graphics.setFont(UI.font(16))
  Theme.setColor("primary")
  love.graphics.printf(self.active.title, x + 14, y + 12, w - 28, "left")

  love.graphics.setFont(UI.font(12))
  Theme.setColor("text")
  love.graphics.printf(self.active.body, x + 14, y + 40, w - 28, "left")

  local bw = (w - 42) * 0.5
  local by = y + h - 38
  local labels = { self.active.confirmLabel, self.active.cancelLabel }
  for i = 1, 2 do
    local bx = x + 14 + (i - 1) * (bw + 14)
    local isSel = (self.active.selected == i)
    Theme.setColor(isSel and "primary" or "surface")
    love.graphics.rectangle("fill", bx, by, bw, 26, 4, 4)
    UI.drawFocusChrome(bx, by, bw, 26, isSel)
    love.graphics.setFont(UI.font(13))
    Theme.setColor(isSel and "onPrimary" or "text")
    love.graphics.printf(labels[i], bx, by + 5, bw, "center")
  end
end

UI.Modal = Modal

-- ---------------------------------------------------------------------------
-- Pure Gamepad OnScreenKeyboard (100% D-pad navigable inside safeRect)
-- ---------------------------------------------------------------------------
local OSK = {}
OSK.__index = OSK

local OSK_ROWS = {
  { "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P" },
  { "A", "S", "D", "F", "G", "H", "J", "K", "L", "-" },
  { "Z", "X", "C", "V", "B", "N", "M", "_", ".", "DEL" },
  { "SPACE", "CLR", "CANCEL", "DONE" }
}

function OSK.new(opts)
  opts = opts or {}
  return setmetatable({
    text = opts.text or "PORTABLE",
    maxLen = opts.maxLen or 20,
    row = 1,
    col = 1,
    onDone = opts.onDone,
    onCancel = opts.onCancel
  }, OSK)
end

function OSK:update(input)
  for _, dir in ipairs(input.navEvents) do
    if dir == "up" then
      self.row = ((self.row - 2) % #OSK_ROWS) + 1
      self.col = math.min(self.col, #OSK_ROWS[self.row])
    elseif dir == "down" then
      self.row = (self.row % #OSK_ROWS) + 1
      self.col = math.min(self.col, #OSK_ROWS[self.row])
    elseif dir == "left" then
      self.col = ((self.col - 2) % #OSK_ROWS[self.row]) + 1
    elseif dir == "right" then
      self.col = (self.col % #OSK_ROWS[self.row]) + 1
    end
  end

  if input:consume("confirm", "ui") then
    local key = OSK_ROWS[self.row][self.col]
    if key == "DEL" then
      if #self.text > 0 then self.text = string.sub(self.text, 1, -2) end
    elseif key == "SPACE" then
      if #self.text < self.maxLen then self.text = self.text .. " " end
    elseif key == "CLR" then
      self.text = ""
    elseif key == "CANCEL" then
      if self.onCancel then self.onCancel() end
    elseif key == "DONE" then
      if self.onDone then self.onDone(self.text) end
    else
      if #self.text < self.maxLen then self.text = self.text .. key end
    end
  elseif input:consume("alt", "ui") then
    if #self.text > 0 then self.text = string.sub(self.text, 1, -2) end
  elseif input:consume("cancel", "ui") then
    if self.onCancel then self.onCancel() end
  end
end

function OSK:draw(safeRect, x, y, w, h)
  Theme.setColor("surface")
  love.graphics.rectangle("fill", x, y, w, h, 5, 5)
  Theme.setColor("border")
  love.graphics.rectangle("line", x, y, w, h, 5, 5)

  -- Input buffer bar
  Theme.setColor("bg")
  love.graphics.rectangle("fill", x + 10, y + 10, w - 20, 28, 4, 4)
  Theme.setColor("focus")
  love.graphics.rectangle("line", x + 10, y + 10, w - 20, 28, 4, 4)
  love.graphics.setFont(UI.font(15))
  Theme.setColor("text")
  love.graphics.print(self.text .. "_", x + 18, y + 15)

  local topY = y + 48
  local rowH = math.floor((h - 58) / #OSK_ROWS)
  for r, cols in ipairs(OSK_ROWS) do
    local cw = (w - 20) / #cols
    for c, label in ipairs(cols) do
      local kx = x + 10 + (c - 1) * cw + 2
      local ky = topY + (r - 1) * rowH + 2
      local kw = cw - 4
      local kh = rowH - 4
      local focused = (r == self.row and c == self.col)
      Theme.setColor(focused and "primary" or "panel")
      love.graphics.rectangle("fill", kx, ky, kw, kh, 3, 3)
      if focused then
        Theme.setColor("focus")
        love.graphics.rectangle("line", kx - 1, ky - 1, kw + 2, kh + 2, 3, 3)
      end
      love.graphics.setFont(UI.font(#label > 2 and 11 or 13))
      Theme.setColor(focused and "onPrimary" or "text")
      love.graphics.printf(label, kx, ky + math.floor((kh - 13) / 2), kw, "center")
    end
  end
end

UI.OSK = OSK

-- ---------------------------------------------------------------------------
-- DebugHUD: non-intrusive SafeRect + FPS + Lua memory overlay
-- ---------------------------------------------------------------------------
function UI.drawDebugHUD(layout, showSafeZone)
  if showSafeZone then
    local sr = layout.safeRect
    Theme.setColor("ok", 0.55)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", sr.x, sr.y, sr.w, sr.h)
  end
  local fps = love.timer and love.timer.getFPS() or 0
  local memKB = collectgarbage("count")
  love.graphics.setFont(UI.font(10))
  Theme.setColor("warn")
  love.graphics.printf(
    string.format("%dx%d (%s) %dFPS %.0fKB", layout.pxW, layout.pxH, layout.aspect, fps, memKB),
    layout.safeRect.x, layout.safeRect.y + layout.safeRect.h - 36, layout.safeRect.w, "right"
  )
end

return UI
