-- Portable Adaptive UI, Theme, Input Remapper & Engine SDK Showcase (LÖVE 11.5)
-- Exercises display.lua, theme.lua, input.lua, ui.lua, and engine.lua across
-- 3:2, 4:3, 1:1, and 16:9 viewports and all 5 handheld themes.

local srcDir = love.filesystem.getSource()
package.path = srcDir .. "/../../sdk/lua/?.lua;" .. srcDir .. "/../../sdk/lua/?/init.lua;" .. package.path

local Portable = require("portable")
local UI = Portable.UI
local Theme = Portable.Theme
local Display = Portable.Display

local Showcase = {}

local TABS = { "1:THEMES", "2:REMAP", "3:OSK", "4:ENGINE" }
local REMAP_ACTIONS = { "confirm", "cancel", "alt", "inspect", "menu" }
local CAPTURE_CHOICES = { "south", "east", "west", "north", "l2", "r2", "start" }

local function createShowcaseScene(engine)
  local scene = {
    tab = 1,
    grid = UI.FocusGrid.new(),
    toast = UI.Toast.new(),
    modal = UI.Modal.new(),
    osk = nil,
    typedName = "POCKET-SHIFT",
    safeOverlay = true,
    sliderEditing = false,
    capturingAction = nil,
    captureIdx = 1,
    -- Mini engine arena state (Tab 4)
    player = { x = 120, y = 80, vx = 0, vy = 0, vyJump = 0, z = 0, coins = 0 },
    coin = { x = 180, y = 80 },
    pulseTime = 0,
    selftest = (os.getenv("PORTABLE_SELFTEST") == "1"),
    selftestStep = 0
  }

  function scene:enter()
    self.toast:push("Welcome! [L1/R1] Switch Tab · [Y/V] Cycle Screen Aspect", "ok", 3.0)
  end

  function scene:handleScreenCycle()
    local preset = engine.display:nextPreset()
    self.toast:push("Viewport: " .. preset.label .. " [" .. preset.ratio .. "]", "ok", 2.0)
    engine.audio:play("blip")
  end

  function scene:update(dt)
    self.pulseTime = self.pulseTime + dt
    self.toast:update(dt)

    if self.selftest then
      self.selftestStep = self.selftestStep + 1
      if self.selftestStep == 1 then
        for _, th in ipairs(Theme.list()) do
          local ok = Theme.set(th.id, false)
          assert(ok, "Theme.set failed: " .. th.id)
        end
        Theme.set("midnight_neon", false)
      elseif self.selftestStep == 2 then
        for _, p in ipairs(Display.PRESETS) do
          engine.display:setPreset(p.id)
          assert(engine.display.layout ~= nil)
        end
        engine.display:setPreset("rg351p")
      elseif self.selftestStep == 3 then
        local ok = engine.input:rebind("ui", "confirm", "east", true)
        assert(ok)
        local g = engine.input:glyph("confirm", "ui")
        assert(type(g) == "string" and #g > 0)
        engine.input:resetDefaults()
      elseif self.selftestStep == 4 then
        engine.camera:addTrauma(0.4)
        engine.audio:play("jump")
        self.tab = 4
      elseif self.selftestStep >= 6 then
        print(string.format("UI_SHOWCASE_SELFTEST_OK themes=%d presets=%d", #Theme.list(), #Display.PRESETS))
        love.event.quit(0)
        return
      end
    end

    if self.modal:isOpen() then
      self.modal:update(engine.input)
      return
    end

    if self.osk then
      self.osk:update(engine.input)
      return
    end

    if self.capturingAction then
      for _, p in ipairs(CAPTURE_CHOICES) do
        if engine.input.physPressed[p] then
          local ok, swapped = engine.input:rebind("ui", self.capturingAction, p, true)
          if ok then
            engine.audio:play("confirm")
            self.toast:push(
              self.capturingAction .. " -> " .. engine.input:glyphForPhysical(p) ..
              (swapped and (" (swapped " .. swapped .. ")") or ""),
              "ok", 2.4
            )
          end
          self.capturingAction = nil
          return
        end
      end
      return
    end

    -- Global tab switching (unless slider editing)
    if not self.sliderEditing then
      if engine.input:consume("prev_tab", "ui") then
        self.tab = ((self.tab - 2) % #TABS) + 1
        engine.audio:play("blip")
      elseif engine.input:consume("next_tab", "ui") then
        self.tab = (self.tab % #TABS) + 1
        engine.audio:play("blip")
      elseif engine.input:consume("inspect", "ui") then
        self:handleScreenCycle()
      end
    end

    -- Tab 4 live mini arena
    if self.tab == 4 then
      engine.input:setContext("game")
      local ax, ay = engine.input.axes.lx, engine.input.axes.ly
      if engine.input.physDown["left"] then ax = -1 elseif engine.input.physDown["right"] then ax = 1 end
      if engine.input.physDown["up"] then ay = -1 elseif engine.input.physDown["down"] then ay = 1 end
      self.player.vx = ax * 95
      self.player.vy = ay * 95

      if engine.input:consume("jump", "game") and self.player.z == 0 then
        self.player.vyJump = 140
        engine.audio:play("jump")
      end
      if engine.input:consume("action", "game") then
        engine.camera:addTrauma(0.55)
        engine.audio:play("hit")
      end
      if engine.input:consume("prev", "game") then
        engine.input:setContext("ui")
        self.tab = 3
      elseif engine.input:consume("next", "game") then
        engine.input:setContext("ui")
        self.tab = 1
      end
      return
    end

    engine.input:setContext("ui")

    if self.sliderEditing then
      for _, dir in ipairs(engine.input.navEvents) do
        if dir == "left" then
          engine.input.deadzone = math.max(0.02, engine.input.deadzone - 0.02)
          engine.audio:play("blip")
        elseif dir == "right" then
          engine.input.deadzone = math.min(0.45, engine.input.deadzone + 0.02)
          engine.audio:play("blip")
        end
      end
      if engine.input:consume("confirm", "ui") or engine.input:consume("cancel", "ui") then
        self.sliderEditing = false
        engine.audio:play("confirm")
      end
      return
    end

    -- FocusGrid navigation
    for _, dir in ipairs(engine.input.navEvents) do
      local before = self.grid.focusedId
      self.grid:move(dir)
      if self.grid.focusedId ~= before then
        engine.audio:play("blip")
      end
    end

    if engine.input:consume("confirm", "ui") then
      local fid = self.grid:ensureValid()
      if self.tab == 1 then
        if fid == "toggle_safe" then
          self.safeOverlay = not self.safeOverlay
          engine.audio:play("confirm")
        elseif fid == "btn_aspect" then
          self:handleScreenCycle()
        elseif fid and string.sub(fid, 1, 6) == "theme_" then
          local tid = string.sub(fid, 7)
          Theme.set(tid)
          engine.audio:play("confirm")
          self.toast:push("Theme: " .. Theme.current().name, "ok", 2.0)
        end
      elseif self.tab == 2 then
        if fid == "btn_glyphset" then
          local gs = engine.input:nextGlyphSet()
          engine.audio:play("confirm")
          self.toast:push("Glyph set: " .. string.upper(gs), "ok", 2.0)
        elseif fid == "slider_deadzone" then
          self.sliderEditing = true
          engine.audio:play("blip")
        elseif fid == "btn_reset_map" then
          self.modal:open({
            title = "Reset Input Mapping?",
            body = "Restore default physical-v1 bindings and 0.16 stick deadzone?",
            confirmLabel = "Reset",
            cancelLabel = "Keep",
            danger = true,
            onConfirm = function()
              engine.input:resetDefaults()
              engine.audio:play("confirm")
              self.toast:push("Bindings restored to defaults", "warn", 2.0)
            end
          })
        elseif fid and string.sub(fid, 1, 6) == "remap_" then
          self.capturingAction = string.sub(fid, 7)
          engine.audio:play("blip")
        end
      elseif self.tab == 3 then
        if fid == "btn_open_osk" then
          self.osk = UI.OSK.new({
            text = self.typedName,
            onDone = function(txt)
              self.typedName = txt
              self.osk = nil
              engine.audio:play("confirm")
              self.toast:push("Saved label: " .. txt, "ok", 2.0)
            end,
            onCancel = function()
              self.osk = nil
              engine.audio:play("cancel")
            end
          })
          engine.audio:play("confirm")
        elseif fid == "btn_open_modal" then
          self.modal:open({
            title = "Portable Save Slot Check",
            body = "Write '" .. self.typedName .. "' into dual-slot A/B JSON SaveStore?",
            confirmLabel = "Save",
            cancelLabel = "Cancel",
            onConfirm = function()
              local ok, rev = engine.saves:write("showcase", { name = self.typedName, theme = Theme.current().id })
              engine.audio:play(ok and "coin" or "cancel")
              self.toast:push(ok and ("Saved rev #" .. tostring(rev)) or "Save failed", ok and "ok" or "danger", 2.2)
            end
          })
        end
      end
    end
  end

  function scene:fixedUpdate(fixedDt)
    if self.tab ~= 4 then return end
    local wm = engine.display.worldMetrics
    local p = self.player
    p.x = math.max(16, math.min(wm.vw - 16, p.x + p.vx * fixedDt))
    p.y = math.max(24, math.min(wm.vh - 18, p.y + p.vy * fixedDt))
    if p.z > 0 or p.vyJump > 0 then
      p.z = p.z + p.vyJump * fixedDt
      p.vyJump = p.vyJump - 460 * fixedDt
      if p.z <= 0 then p.z = 0; p.vyJump = 0 end
    end
    local dist = math.sqrt((p.x - self.coin.x) ^ 2 + (p.y - self.coin.y) ^ 2)
    if dist < 14 then
      p.coins = p.coins + 1
      engine.audio:play("coin")
      engine.camera:addTrauma(0.25)
      self.coin.x = 24 + math.floor((math.sin(self.pulseTime * 19.3) * 0.5 + 0.5) * math.max(40, wm.vw - 48))
      self.coin.y = 28 + math.floor((math.cos(self.pulseTime * 13.7) * 0.5 + 0.5) * math.max(40, wm.vh - 56))
    end
  end

  function scene:drawWorld(wm)
    if self.tab ~= 4 then return end
    engine.camera.x = wm.vw * 0.5
    engine.camera.y = wm.vh * 0.5

    -- Pixel checkerboard world floor (integer crisp!)
    Theme.setColor("surface")
    love.graphics.rectangle("fill", 8, 20, wm.vw - 16, wm.vh - 28)
    Theme.setColor("border")
    love.graphics.rectangle("line", 8, 20, wm.vw - 16, wm.vh - 28)

    -- Coin
    Theme.setColor("warn")
    love.graphics.circle("fill", self.coin.x, self.coin.y, 5)
    -- Shadow + Player
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.ellipse("fill", self.player.x, self.player.y + 5, 7, 3)
    Theme.setColor("primary")
    love.graphics.rectangle("fill", self.player.x - 6, self.player.y - 6 - self.player.z * 0.25, 12, 12)
  end

  function scene:drawUI(layout)
    local sr = layout.safeRect
    self.grid:clear()

    local tabH = UI.drawTabBar(TABS, self.tab, sr, engine.input)
    local bodyY = sr.y + tabH + 8
    local bodyH = sr.h - tabH - 36

    if self.tab == 1 then
      local cols = Display.columnsForAspect(layout, 145, 8)
      local gap = 8
      local cardW = (sr.w - (cols - 1) * gap) / cols
      local themes = Theme.list()

      -- Top controls row
      local rowH = 30
      local halfW = (sr.w - gap) * 0.5
      self.grid:register({ id = "btn_aspect", x = sr.x, y = bodyY, w = halfW, h = rowH })
      UI.drawCard(sr.x, bodyY, halfW, rowH, {
        title = "Screen: " .. engine.display:getPreset().label,
        focused = self.grid:isFocused("btn_aspect"),
        badgeColor = "accent"
      })

      self.grid:register({ id = "toggle_safe", x = sr.x + halfW + gap, y = bodyY, w = halfW, h = rowH })
      UI.drawToggle(sr.x + halfW + gap, bodyY, halfW, rowH, "5% SafeZone Box", self.safeOverlay, self.grid:isFocused("toggle_safe"))

      local cardsY = bodyY + rowH + 8
      local cardH = 44
      for i, th in ipairs(themes) do
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local cx = sr.x + col * (cardW + gap)
        local cy = cardsY + row * (cardH + gap)
        local nid = "theme_" .. th.id
        local active = (Theme.current().id == th.id)
        self.grid:register({ id = nid, x = cx, y = cy, w = cardW, h = cardH })
        UI.drawCard(cx, cy, cardW, cardH, {
          title = (active and "* " or "") .. th.name,
          subtitle = th.hex.bg .. " / " .. th.hex.primary,
          focused = self.grid:isFocused(nid),
          badgeColor = active and "ok" or "primary"
        })
      end

    elseif self.tab == 2 then
      local gap = 8
      local halfW = (sr.w - gap) * 0.5
      self.grid:register({ id = "btn_glyphset", x = sr.x, y = bodyY, w = halfW, h = 34 })
      UI.drawCard(sr.x, bodyY, halfW, 34, {
        title = "Glyphs: " .. string.upper(engine.input.glyphSet),
        subtitle = "Confirm=" .. engine.input:glyph("confirm", "ui"),
        focused = self.grid:isFocused("btn_glyphset"),
        badgeColor = "accent"
      })

      self.grid:register({ id = "slider_deadzone", x = sr.x + halfW + gap, y = bodyY, w = halfW, h = 34 })
      UI.drawSlider(
        sr.x + halfW + gap, bodyY, halfW, 34,
        "Deadzone", engine.input.deadzone, 0.02, 0.45,
        self.grid:isFocused("slider_deadzone"), self.sliderEditing
      )

      local cols = Display.columnsForAspect(layout, 145, gap)
      local rw = (sr.w - (cols - 1) * gap) / cols
      local ry0 = bodyY + 42
      for i, act in ipairs(REMAP_ACTIONS) do
        local c = (i - 1) % cols
        local r = math.floor((i - 1) / cols)
        local x = sr.x + c * (rw + gap)
        local y = ry0 + r * 44
        local nid = "remap_" .. act
        local glyph, phys = engine.input:glyph(act, "ui")
        local isCap = (self.capturingAction == act)
        self.grid:register({ id = nid, x = x, y = y, w = rw, h = 38 })
        UI.drawCard(x, y, rw, 38, {
          title = isCap and ("Press button for " .. act .. "...") or (string.upper(act) .. " -> [" .. glyph .. "]"),
          subtitle = "Physical: " .. tostring(phys),
          focused = self.grid:isFocused(nid),
          badgeColor = isCap and "warn" or "primary"
        })
      end

      local resetY = bodyY + bodyH - 34
      self.grid:register({ id = "btn_reset_map", x = sr.x, y = resetY, w = sr.w, h = 30 })
      UI.drawCard(sr.x, resetY, sr.w, 30, {
        title = "Reset Input Defaults",
        focused = self.grid:isFocused("btn_reset_map"),
        badgeColor = "danger"
      })

    elseif self.tab == 3 then
      if self.osk then
        self.osk:draw(sr, sr.x, bodyY, sr.w, bodyH)
      else
        self.grid:register({ id = "btn_open_osk", x = sr.x, y = bodyY, w = sr.w, h = 48 })
        UI.drawCard(sr.x, bodyY, sr.w, 48, {
          title = "Open Gamepad Keyboard (Value: " .. self.typedName .. ")",
          subtitle = "Press Confirm to type using D-Pad only",
          focused = self.grid:isFocused("btn_open_osk"),
          badgeColor = "primary"
        })

        self.grid:register({ id = "btn_open_modal", x = sr.x, y = bodyY + 58, w = sr.w, h = 48 })
        UI.drawCard(sr.x, bodyY + 58, sr.w, 48, {
          title = "Test Dual-Slot A/B SaveStore Modal",
          subtitle = "Saves JSON payload with FNV-1a checksum to love.filesystem",
          focused = self.grid:isFocused("btn_open_modal"),
          badgeColor = "ok"
        })
      end

    elseif self.tab == 4 then
      love.graphics.setFont(UI.font(13))
      Theme.setColor("text")
      love.graphics.print(
        string.format(
          "Coins: %d  |  [%s] Jump  [%s] Shake  [Y] Aspect  (World %dx%d @ %dx)",
          self.player.coins,
          engine.input:glyph("jump", "game"),
          engine.input:glyph("action", "game"),
          engine.display.worldMetrics.vw,
          engine.display.worldMetrics.vh,
          engine.display.worldMetrics.scale
        ),
        sr.x, bodyY
      )
    end

    UI.drawStatusBar(
      sr,
      string.format("[%s] Select  [%s] Aspect  Theme: %s",
        engine.input:glyph("confirm", "ui"),
        engine.input:glyph("inspect", "ui"),
        Theme.current().name),
      string.format("%s %s", layout.pxW .. "x" .. layout.pxH, string.upper(engine.input.glyphSet))
    )

    UI.drawDebugHUD(layout, self.safeOverlay)
    self.toast:draw(sr)
    self.modal:draw(layout)
  end

  return scene
end

local engine

function love.load()
  engine = Portable.Engine.new({ identity = "portable_ui_showcase", hz = 60, targetShort = 160 })
  engine.scenes:push(createShowcaseScene(engine))
end

function love.update(dt) engine:update(dt) end
function love.draw() engine:draw() end
function love.resize() engine.display:invalidate() end
function love.focus(active) engine:setFocused(active) end
function love.gamepadpressed(js, key) engine.input:button(js, key, true) end
function love.gamepadreleased(js, key) engine.input:button(js, key, false) end
function love.gamepadaxis(js, axis, val) engine.input:axis(js, axis, val) end
function love.joystickremoved(js) engine.input:clearFocusLoss() end
function love.keypressed(key, scan, rep)
  if key == "escape" then love.event.quit(0); return end
  if key == "f1" then engine.display:nextPreset(); return end
  if key == "f2" then Theme.next(); return end
  if not rep then engine.input:key(key, true) end
end
function love.keyreleased(key) engine.input:key(key, false) end
