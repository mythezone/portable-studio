-- Portable RG351P Hardware Inspector (LÖVE 11.5 / LuaJIT 5.1)
-- Native 480x320 (3:2) diagnostic & minimal Linux bring-up verification app.
-- All on-screen labels use ASCII to avoid missing-glyph boxes on bare Linux KMSDRM.

local LOGICAL_W = 480
local LOGICAL_H = 320

local COLORS = {
  bg      = {0.04, 0.06, 0.10, 1},
  panel   = {0.08, 0.12, 0.19, 1},
  border  = {0.20, 0.30, 0.45, 1},
  accent  = {0.22, 0.74, 0.97, 1},
  ok      = {0.20, 0.83, 0.60, 1},
  warn    = {0.98, 0.75, 0.14, 1},
  bad     = {0.98, 0.44, 0.52, 1},
  text    = {0.95, 0.97, 0.99, 1},
  muted   = {0.58, 0.64, 0.72, 1}
}

local TABS = {"1:SYS", "2:PAD", "3:AV", "4:NET"}

local BUTTON_ORDER = {
  "dpup", "dpdown", "dpleft", "dpright",
  "a", "b", "x", "y",
  "leftshoulder", "rightshoulder",
  "leftstick", "rightstick",
  "back", "start",
  "lt", "rt"
}

local BUTTON_LABELS = {
  dpup = "UP", dpdown = "DN", dpleft = "LT", dpright = "RT",
  a = "A", b = "B", x = "X", y = "Y",
  leftshoulder = "L1", rightshoulder = "R1",
  leftstick = "L3", rightstick = "R3",
  back = "SEL", start = "STA",
  lt = "L2", rt = "R2"
}

local state = {
  tab = 1,
  hw = {},
  hwPath = os.getenv("PORTABLE_HW_REPORT") or "/tmp/portable-hw-report.json",
  hwStatus = "pending",
  storeApps = {},
  storeRevision = 0,
  storeStatus = "not loaded",
  frameHistory = {},
  activeButtons = {},
  verifiedButtons = {},
  axes = {lx = 0, ly = 0, rx = 0, ry = 0, lt = 0, rt = 0},
  stickTrace = {},
  rumbleStatus = "Ready (press X / C)",
  audioStatus = "Ready (press A / Z)",
  avPattern = 0, -- 0:dashboard, 1:480x320 grid, 2:240x160 2x GBA grid, 3:color bars, 4:white, 5:red, 6:green, 7:blue
  comboTimer = 0,
  selftest = (os.getenv("PORTABLE_SELFTEST") == "1"),
  selftestFrames = 0,
  lastProbeAt = "-"
}

-- ---------------------------------------------------------------------------
-- Tiny pure-Lua JSON decoder (LuaJIT 5.1 safe, zero external deps)
-- ---------------------------------------------------------------------------
local function decode_json(str)
  if type(str) ~= "string" or #str == 0 then
    return nil, "empty input"
  end
  local pos = 1
  local len = #str

  local function skip_ws()
    while pos <= len do
      local c = string.sub(str, pos, pos)
      if c == " " or c == "\t" or c == "\r" or c == "\n" then
        pos = pos + 1
      else
        break
      end
    end
  end

  local parse_val

  local function parse_str()
    pos = pos + 1 -- skip opening quote
    local out = {}
    while pos <= len do
      local c = string.sub(str, pos, pos)
      if c == '"' then
        pos = pos + 1
        return table.concat(out)
      elseif c == "\\" then
        pos = pos + 1
        local esc = string.sub(str, pos, pos)
        if esc == "n" then out[#out + 1] = "\n"
        elseif esc == "r" then out[#out + 1] = "\r"
        elseif esc == "t" then out[#out + 1] = "\t"
        elseif esc == '"' then out[#out + 1] = '"'
        elseif esc == "\\" then out[#out + 1] = "\\"
        elseif esc == "/" then out[#out + 1] = "/"
        else out[#out + 1] = esc end
        pos = pos + 1
      else
        out[#out + 1] = c
        pos = pos + 1
      end
    end
    return nil, "unterminated string"
  end

  local function parse_num()
    local s, e = string.find(str, "^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    if not s then return nil, "bad number" end
    pos = e + 1
    return tonumber(string.sub(str, s, e))
  end

  local function parse_arr()
    pos = pos + 1
    local arr = {}
    skip_ws()
    if string.sub(str, pos, pos) == "]" then
      pos = pos + 1
      return arr
    end
    while pos <= len do
      local v, err = parse_val()
      if err then return nil, err end
      arr[#arr + 1] = v
      skip_ws()
      local ch = string.sub(str, pos, pos)
      if ch == "," then
        pos = pos + 1
      elseif ch == "]" then
        pos = pos + 1
        return arr
      else
        return nil, "expected , or ]"
      end
    end
    return nil, "unterminated array"
  end

  local function parse_obj()
    pos = pos + 1
    local obj = {}
    skip_ws()
    if string.sub(str, pos, pos) == "}" then
      pos = pos + 1
      return obj
    end
    while pos <= len do
      skip_ws()
      if string.sub(str, pos, pos) ~= '"' then
        return nil, "expected string key"
      end
      local k, kerr = parse_str()
      if kerr then return nil, kerr end
      skip_ws()
      if string.sub(str, pos, pos) ~= ":" then
        return nil, "expected :"
      end
      pos = pos + 1
      local v, verr = parse_val()
      if verr then return nil, verr end
      obj[k] = v
      skip_ws()
      local ch = string.sub(str, pos, pos)
      if ch == "," then
        pos = pos + 1
      elseif ch == "}" then
        pos = pos + 1
        return obj
      else
        return nil, "expected , or }"
      end
    end
    return nil, "unterminated object"
  end

  parse_val = function()
    skip_ws()
    local c = string.sub(str, pos, pos)
    if c == '"' then return parse_str()
    elseif c == "{" then return parse_obj()
    elseif c == "[" then return parse_arr()
    elseif c == "t" and string.sub(str, pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif c == "f" and string.sub(str, pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif c == "n" and string.sub(str, pos, pos + 3) == "null" then pos = pos + 4; return nil
    elseif c == "-" or (c >= "0" and c <= "9") then return parse_num()
    end
    return nil, "unexpected token at " .. tostring(pos)
  end

  local ok, res, err = pcall(parse_val)
  if not ok then return nil, tostring(res) end
  return res, err
end

local function read_file_text(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

local function run_probe()
  local srcDir = love.filesystem.getSource()
  local probeCandidates = {
    srcDir .. "/../../rg-system/rg351p/hw-probe.sh",
    "/opt/portable/rg351p/hw-probe.sh"
  }
  for _, p in ipairs(probeCandidates) do
    local f = io.open(p, "rb")
    if f then
      f:close()
      os.execute('sh "' .. p .. '" "' .. state.hwPath .. '" >/dev/null 2>&1')
      break
    end
  end

  local raw = read_file_text(state.hwPath)
  if not raw then
    state.hwStatus = "no report (" .. state.hwPath .. ")"
    state.hw = {
      os = love.system.getOS(),
      model = "Unprobed Device",
      memTotalMiB = 0,
      memAvailMiB = 0,
      displayModes = "480x320",
      audio = "unknown",
      netIfaces = ""
    }
    return
  end

  local parsed, err = decode_json(raw)
  if parsed then
    state.hw = parsed
    state.hwStatus = "OK"
    state.lastProbeAt = tostring(parsed.timestamp or "-")
  else
    state.hwStatus = "parse err: " .. tostring(err)
  end
end

local function load_unistore()
  local srcDir = love.filesystem.getSource()
  local candidates = {
    srcDir .. "/../../registry/store.unistore.json",
    "/opt/portable/registry/store.unistore.json",
    "/roms/ports/portable-store.unistore.json"
  }
  for _, p in ipairs(candidates) do
    local raw = read_file_text(p)
    if raw then
      local parsed, err = decode_json(raw)
      if parsed and parsed.storeInfo and parsed.storeContent then
        state.storeRevision = tonumber(parsed.storeInfo.revision or 0) or 0
        state.storeApps = parsed.storeContent
        state.storeStatus = string.format("OK (%d pkgs, rev %d)", #state.storeApps, state.storeRevision)
        return
      else
        state.storeStatus = "JSON error: " .. tostring(err)
        return
      end
    end
  end
  state.storeStatus = "store.unistore.json not found"
end

local function generate_tone_sound(freqLeft, freqRight, durSec)
  local rate = 44100
  local samples = math.floor(rate * durSec)
  local sd = love.sound.newSoundData(samples, rate, 16, 2)
  for i = 0, samples - 1 do
    local t = i / rate
    local env = 1.0
    if t < 0.02 then env = t / 0.02 end
    if t > durSec - 0.04 then env = math.max(0, (durSec - t) / 0.04) end
    local l = freqLeft > 0 and math.sin(2 * math.pi * freqLeft * t) * 0.35 * env or 0
    local r = freqRight > 0 and math.sin(2 * math.pi * freqRight * t) * 0.35 * env or 0
    sd:setSample(i, 1, l)
    sd:setSample(i, 2, r)
  end
  return sd
end

local function play_av_test()
  local ok, err = pcall(function()
    local sL = love.audio.newSource(generate_tone_sound(440, 0, 0.22), "static")
    local sR = love.audio.newSource(generate_tone_sound(0, 660, 0.22), "static")
    local sB = love.audio.newSource(generate_tone_sound(523.25, 783.99, 0.25), "static")
    sL:play()
    state.pendingAudio = {
      {delay = 0.24, src = sR},
      {delay = 0.48, src = sB}
    }
  end)
  if ok then
    state.audioStatus = "Playing L(440Hz) -> R(660Hz) -> Stereo"
  else
    state.audioStatus = "Audio err: " .. tostring(err)
  end
end

local function trigger_rumble()
  local joysticks = love.joystick.getJoysticks()
  if #joysticks == 0 then
    state.rumbleStatus = "No SDL joystick attached"
    return
  end
  local js = joysticks[1]
  if js:isVibrationSupported() then
    local ok = js:setVibration(0.75, 0.75, 0.35)
    state.rumbleStatus = ok and ("Rumble pulsed: " .. js:getName()) or "setVibration returned false"
  else
    state.rumbleStatus = "SDL vibration unsupported (check pwm-vibrator)"
  end
end

function love.load()
  love.graphics.setDefaultFilter("nearest", "nearest")
  state.canvas = love.graphics.newCanvas(LOGICAL_W, LOGICAL_H)
  state.font = love.graphics.newFont(12)
  state.smallFont = love.graphics.newFont(10)
  love.graphics.setFont(state.font)

  run_probe()
  load_unistore()
end

local function handle_action(btn)
  state.verifiedButtons[btn] = true
  if btn == "leftshoulder" then
    state.avPattern = 0
    state.tab = ((state.tab - 2) % #TABS) + 1
  elseif btn == "rightshoulder" then
    state.avPattern = 0
    state.tab = (state.tab % #TABS) + 1
  elseif state.tab == 1 and btn == "a" then
    run_probe()
  elseif state.tab == 2 and btn == "x" then
    trigger_rumble()
  elseif state.tab == 3 and btn == "a" then
    play_av_test()
  elseif state.tab == 3 and btn == "y" then
    state.avPattern = (state.avPattern + 1) % 8
  elseif state.tab == 4 and btn == "a" then
    run_probe()
    load_unistore()
  end
end

function love.keypressed(key)
  if key == "escape" then
    love.event.quit(0)
    return
  end
  local map = {
    ["["] = "leftshoulder",
    ["]"] = "rightshoulder",
    up = "dpup", down = "dpdown", left = "dpleft", right = "dpright",
    z = "a", ["return"] = "a", space = "a",
    x = "b",
    c = "x",
    v = "y",
    tab = "back"
  }
  if key == "1" then state.tab = 1; state.avPattern = 0
  elseif key == "2" then state.tab = 2; state.avPattern = 0
  elseif key == "3" then state.tab = 3; state.avPattern = 0
  elseif key == "4" then state.tab = 4; state.avPattern = 0
  elseif map[key] then
    state.activeButtons[map[key]] = true
    handle_action(map[key])
  end
end

function love.keyreleased(key)
  local map = {
    up = "dpup", down = "dpdown", left = "dpleft", right = "dpright",
    z = "a", ["return"] = "a", space = "a",
    x = "b", c = "x", v = "y", tab = "back"
  }
  if map[key] then
    state.activeButtons[map[key]] = nil
  end
end

function love.gamepadpressed(_, button)
  state.activeButtons[button] = true
  handle_action(button)
end

function love.gamepadreleased(_, button)
  state.activeButtons[button] = nil
end

function love.update(dt)
  local ms = dt * 1000
  state.frameHistory[#state.frameHistory + 1] = ms
  if #state.frameHistory > 90 then
    table.remove(state.frameHistory, 1)
  end

  if state.pendingAudio then
    for i = #state.pendingAudio, 1, -1 do
      local item = state.pendingAudio[i]
      item.delay = item.delay - dt
      if item.delay <= 0 then
        item.src:play()
        table.remove(state.pendingAudio, i)
      end
    end
  end

  local joysticks = love.joystick.getJoysticks()
  if #joysticks > 0 then
    local js = joysticks[1]
    local dead = function(v) return math.abs(v) < 0.08 and 0 or v end
    state.axes.lx = dead(js:getGamepadAxis("leftx"))
    state.axes.ly = dead(js:getGamepadAxis("lefty"))
    state.axes.rx = dead(js:getGamepadAxis("rightx"))
    state.axes.ry = dead(js:getGamepadAxis("righty"))
    state.axes.lt = js:getGamepadAxis("triggerleft")
    state.axes.rt = js:getGamepadAxis("triggerright")

    if state.axes.lt > 0.5 then state.activeButtons["lt"] = true; state.verifiedButtons["lt"] = true else state.activeButtons["lt"] = nil end
    if state.axes.rt > 0.5 then state.activeButtons["rt"] = true; state.verifiedButtons["rt"] = true else state.activeButtons["rt"] = nil end

    if math.abs(state.axes.lx) > 0.1 or math.abs(state.axes.ly) > 0.1 then
      state.stickTrace[#state.stickTrace + 1] = {state.axes.lx, state.axes.ly}
      if #state.stickTrace > 80 then table.remove(state.stickTrace, 1) end
    end

    if js:isGamepadDown("back") and js:isGamepadDown("start") then
      state.comboTimer = state.comboTimer + dt
      if state.comboTimer >= 0.8 then
        love.event.quit(0)
      end
    else
      state.comboTimer = 0
    end
  end

  if state.selftest then
    state.selftestFrames = state.selftestFrames + 1
    state.tab = ((state.selftestFrames - 1) % #TABS) + 1
    if state.selftestFrames == 2 then
      -- Exercise pure Lua audio buffer creation without blocking device speakers
      local sd = generate_tone_sound(440, 660, 0.05)
      assert(sd:getSampleCount() > 0)
    end
    if state.selftestFrames >= 5 then
      print(string.format("HW_INSPECTOR_SELFTEST_OK tabs=%d hw=%s store=%d", #TABS, state.hwStatus, #state.storeApps))
      love.event.quit(0)
    end
  end
end

local function set_color(c)
  love.graphics.setColor(c[1], c[2], c[3], c[4] or 1)
end

local function draw_card(x, y, w, h, title)
  set_color(COLORS.panel)
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  set_color(COLORS.border)
  love.graphics.rectangle("line", x, y, w, h, 4, 4)
  if title then
    set_color(COLORS.accent)
    love.graphics.setFont(state.smallFont)
    love.graphics.print(title, x + 8, y + 5)
    love.graphics.setFont(state.font)
  end
end

local function draw_tab_sys()
  local hw = state.hw
  draw_card(10, 38, 226, 130, "SOC & SYSTEM")
  set_color(COLORS.text)
  love.graphics.setFont(state.smallFont)
  local lines = {
    "OS/Arch: " .. tostring(hw.os or "-") .. " / " .. tostring(hw.arch or "-"),
    "Model:   " .. string.sub(tostring(hw.model or "-"), 1, 24),
    "Kernel:  " .. string.sub(tostring(hw.kernel or "-"), 1, 24),
    "Cores:   " .. tostring(hw.cpuCores or "-") .. "  Temp: " .. tostring(hw.cpuTempC or "N/A") .. " C",
    "Panel:   " .. string.sub(tostring(hw.displayModes or "-"), 1, 24),
    "Audio:   " .. string.sub(tostring(hw.audio or "-"), 1, 24),
    "Probe:   " .. state.hwStatus
  }
  for i, ln in ipairs(lines) do
    love.graphics.print(ln, 18, 42 + i * 16)
  end

  draw_card(244, 38, 226, 130, "MEMORY & RK817 POWER")
  local tot = tonumber(hw.memTotalMiB or 0) or 0
  local avl = tonumber(hw.memAvailMiB or 0) or 0
  local used = math.max(0, tot - avl)
  local pct = tot > 0 and (used / tot) or 0
  set_color(COLORS.text)
  love.graphics.print(string.format("RAM Used: %d / %d MiB (%.0f%%)", used, tot, pct * 100), 252, 60)
  set_color({0.14, 0.20, 0.30, 1})
  love.graphics.rectangle("fill", 252, 76, 206, 12, 2, 2)
  set_color(pct > 0.85 and COLORS.bad or COLORS.ok)
  love.graphics.rectangle("fill", 252, 76, math.floor(206 * math.min(1, pct)), 12, 2, 2)

  set_color(COLORS.text)
  love.graphics.print(string.format("Battery:  %s%% (%s)", tostring(hw.batteryPct or "N/A"), tostring(hw.batteryStatus or "-")), 252, 98)
  love.graphics.print(string.format("Voltage:  %s mV  BL: %s%%", tostring(hw.batteryVoltMv or "N/A"), tostring(hw.backlightPct or "N/A")), 252, 114)
  love.graphics.print("Vibrator: " .. string.sub(tostring(hw.vibrator or "none"), 1, 22), 252, 130)
  local _, _, _, dev = love.graphics.getRendererInfo()
  love.graphics.print("GPU: " .. string.sub(tostring(dev or "-"), 1, 26), 252, 146)

  draw_card(10, 176, 460, 112, "FRAME TIME (TARGET 16.6ms @ 60FPS)  ·  PRESS [A/Z] RE-PROBE")
  set_color(COLORS.muted)
  love.graphics.print("Input Dev: " .. string.sub(tostring(hw.inputDevices or "-"), 1, 60), 18, 196)
  love.graphics.print("USB Bus:   " .. string.sub(tostring(hw.usbDevices or "-"), 1, 60), 18, 211)

  -- Sparkline
  local gx, gy, gw, gh = 18, 232, 444, 46
  set_color({0.05, 0.08, 0.13, 1})
  love.graphics.rectangle("fill", gx, gy, gw, gh)
  local targetY = gy + gh - math.floor((16.67 / 33.33) * gh)
  set_color({0.20, 0.83, 0.60, 0.4})
  love.graphics.line(gx, targetY, gx + gw, targetY)
  for i, ms in ipairs(state.frameHistory) do
    local bx = gx + (i - 1) * 4.9
    local bh = math.min(gh, math.floor((ms / 33.33) * gh))
    set_color(ms > 20 and COLORS.warn or COLORS.accent)
    love.graphics.rectangle("fill", bx, gy + gh - bh, 3, bh)
  end
end

local function draw_tab_pad()
  draw_card(10, 38, 268, 250, "PHYSICAL BUTTON CHECKLIST (PRESS EACH)")
  local verifiedCount = 0
  for i, b in ipairs(BUTTON_ORDER) do
    local col = (i - 1) % 4
    local row = math.floor((i - 1) / 4)
    local bx = 20 + col * 63
    local by = 62 + row * 48
    local isDown = state.activeButtons[b]
    local isDone = state.verifiedButtons[b]
    if isDone then verifiedCount = verifiedCount + 1 end

    if isDown then
      set_color(COLORS.accent)
    elseif isDone then
      set_color({0.10, 0.35, 0.25, 1})
    else
      set_color({0.12, 0.17, 0.26, 1})
    end
    love.graphics.rectangle("fill", bx, by, 56, 38, 4, 4)
    set_color(isDone and COLORS.ok or COLORS.border)
    love.graphics.rectangle("line", bx, by, 56, 38, 4, 4)

    set_color(isDown and COLORS.bg or COLORS.text)
    love.graphics.setFont(state.font)
    love.graphics.printf(BUTTON_LABELS[b], bx, by + 11, 56, "center")
  end

  love.graphics.setFont(state.smallFont)
  set_color(COLORS.accent)
  love.graphics.print(string.format("Verified: %d / %d   [X/C] Pulse Rumble", verifiedCount, #BUTTON_ORDER), 20, 264)

  draw_card(286, 38, 184, 250, "ANALOG STICKS & TRIGGERS")
  local function draw_stick(cx, cy, r, xval, yval, label, drawTrace)
    set_color({0.05, 0.08, 0.13, 1})
    love.graphics.circle("fill", cx, cy, r)
    set_color(COLORS.border)
    love.graphics.circle("line", cx, cy, r)
    love.graphics.line(cx - r, cy, cx + r, cy)
    love.graphics.line(cx, cy - r, cx, cy + r)
    if drawTrace then
      set_color({0.22, 0.74, 0.97, 0.45})
      for _, pt in ipairs(state.stickTrace) do
        love.graphics.circle("fill", cx + pt[1] * (r - 4), cy + pt[2] * (r - 4), 1.5)
      end
    end
    set_color(COLORS.ok)
    love.graphics.circle("fill", cx + xval * (r - 4), cy + yval * (r - 4), 4)
    set_color(COLORS.text)
    love.graphics.printf(string.format("%s (%.2f, %.2f)", label, xval, yval), cx - 55, cy + r + 4, 110, "center")
  end

  draw_stick(336, 102, 34, state.axes.lx, state.axes.ly, "L", true)
  draw_stick(420, 102, 34, state.axes.rx, state.axes.ry, "R", false)

  set_color(COLORS.muted)
  love.graphics.print(string.format("LT: %.2f   RT: %.2f", state.axes.lt, state.axes.rt), 296, 168)
  love.graphics.print("Rumble:", 296, 192)
  set_color(COLORS.warn)
  love.graphics.printf(state.rumbleStatus, 296, 208, 166, "left")

  local joysticks = love.joystick.getJoysticks()
  set_color(COLORS.muted)
  love.graphics.print("SDL Pad: " .. (#joysticks > 0 and string.sub(joysticks[1]:getName(), 1, 20) or "none"), 296, 264)
end

local function draw_tab_av()
  draw_card(10, 38, 460, 115, "RK817 AUDIO CHANNEL & SPEAKER TEST")
  love.graphics.setFont(state.font)
  set_color(COLORS.text)
  love.graphics.print("Press [A / Z] to play: Left 440Hz -> Right 660Hz -> Stereo Chord", 22, 64)
  set_color(COLORS.ok)
  love.graphics.print("Status: " .. state.audioStatus, 22, 92)
  set_color(COLORS.muted)
  love.graphics.setFont(state.smallFont)
  love.graphics.print("Verify both left/right built-in speakers and 3.5mm headphone jack.", 22, 120)

  draw_card(10, 162, 460, 126, "3:2 IPS PANEL (480x320) & 2x GBA (240x160) PIXEL TEST")
  love.graphics.setFont(state.font)
  set_color(COLORS.text)
  love.graphics.print("Press [Y / V] to cycle fullscreen test patterns:", 22, 188)
  set_color(COLORS.accent)
  love.graphics.print("1: 480x320 1px Grid   2: 240x160 2x GBA Grid   3: SMPTE Bars   4-7: Dead-Pixel RGBW", 22, 212)
  set_color(COLORS.muted)
  love.graphics.setFont(state.smallFont)
  love.graphics.print("Check sharpness (no blurry scaling), backlight uniformity, and zero stuck pixels.", 22, 246)
end

local function draw_tab_net()
  draw_card(10, 38, 460, 84, "NETWORK INTERFACES (RTL8188EU / USB-C ETH / USB0)")
  love.graphics.setFont(state.smallFont)
  local ifaces = tostring(state.hw.netIfaces or "")
  set_color(#ifaces > 0 and COLORS.ok or COLORS.warn)
  love.graphics.print("Active IPv4: " .. (#ifaces > 0 and ifaces or "OFFLINE (plug RTL8188EU WiFi or USB-C Ethernet)"), 20, 62)
  set_color(COLORS.text)
  love.graphics.print("Host: " .. tostring(state.hw.hostname or "-") .. "  |  Press [A/Z] to refresh probe & store", 20, 82)
  set_color(COLORS.muted)
  love.graphics.print("SSH tip: ssh ark@<ip> (ArkOS) or ssh root@<ip> (AmberELEC/ROCKNIX)", 20, 100)

  draw_card(10, 130, 460, 158, "GIT UNISTORE CATALOG (registry/store.unistore.json)")
  set_color(COLORS.accent)
  love.graphics.print("Store Status: " .. state.storeStatus, 20, 152)
  set_color(COLORS.text)
  if #state.storeApps == 0 then
    love.graphics.print("No cached UniStore entries loaded.", 20, 176)
  else
    for i = 1, math.min(5, #state.storeApps) do
      local item = state.storeApps[i].info or {}
      love.graphics.print(
        string.format("%d. [%s/%s] %s  v%s  (%s)", i, tostring(item.kind or "?"), tostring(item.runtime or "?"), tostring(item.title or "?"), tostring(item.version or "?"), tostring(item.id or "")),
        20,
        158 + i * 20
      )
    end
  end
end

local function draw_av_pattern()
  local p = state.avPattern
  if p == 1 then
    set_color({0, 0, 0, 1})
    love.graphics.rectangle("fill", 0, 0, LOGICAL_W, LOGICAL_H)
    set_color({0.25, 0.85, 0.95, 0.8})
    for x = 0, LOGICAL_W - 1, 16 do love.graphics.line(x, 0, x, LOGICAL_H) end
    for y = 0, LOGICAL_H - 1, 16 do love.graphics.line(0, y, LOGICAL_W, y) end
    set_color({1, 1, 1, 1})
    love.graphics.rectangle("line", 0.5, 0.5, LOGICAL_W - 1, LOGICAL_H - 1)
    love.graphics.print("480x320 NATIVE 1:1 GRID (PRESS Y/V)", 12, 12)
  elseif p == 2 then
    set_color({0.06, 0.09, 0.14, 1})
    love.graphics.rectangle("fill", 0, 0, LOGICAL_W, LOGICAL_H)
    set_color({0.20, 0.83, 0.60, 0.85})
    for x = 0, LOGICAL_W, 2 do
      if x % 32 == 0 then love.graphics.line(x, 0, x, LOGICAL_H) end
    end
    for y = 0, LOGICAL_H, 2 do
      if y % 32 == 0 then love.graphics.line(0, y, LOGICAL_W, y) end
    end
    love.graphics.rectangle("line", 1, 1, LOGICAL_W - 2, LOGICAL_H - 2)
    set_color({1, 1, 1, 1})
    love.graphics.print("240x160 2x INTEGER GBA FRAME (PRESS Y/V)", 12, 12)
  elseif p == 3 then
    local bars = {
      {1,1,1}, {1,1,0}, {0,1,1}, {0,1,0}, {1,0,1}, {1,0,0}, {0,0,1}, {0,0,0}
    }
    local bw = LOGICAL_W / #bars
    for i, c in ipairs(bars) do
      love.graphics.setColor(c[1], c[2], c[3], 1)
      love.graphics.rectangle("fill", (i - 1) * bw, 0, bw + 1, LOGICAL_H)
    end
  elseif p == 4 then
    love.graphics.setColor(1, 1, 1, 1); love.graphics.rectangle("fill", 0, 0, LOGICAL_W, LOGICAL_H)
  elseif p == 5 then
    love.graphics.setColor(1, 0, 0, 1); love.graphics.rectangle("fill", 0, 0, LOGICAL_W, LOGICAL_H)
  elseif p == 6 then
    love.graphics.setColor(0, 1, 0, 1); love.graphics.rectangle("fill", 0, 0, LOGICAL_W, LOGICAL_H)
  elseif p == 7 then
    love.graphics.setColor(0, 0, 1, 1); love.graphics.rectangle("fill", 0, 0, LOGICAL_W, LOGICAL_H)
  end
end

function love.draw()
  love.graphics.setCanvas(state.canvas)
  love.graphics.clear(COLORS.bg)

  if state.avPattern > 0 then
    draw_av_pattern()
  else
    -- Header tab bar
    set_color(COLORS.panel)
    love.graphics.rectangle("fill", 0, 0, LOGICAL_W, 30)
    set_color(COLORS.border)
    love.graphics.line(0, 30, LOGICAL_W, 30)

    love.graphics.setFont(state.font)
    set_color(COLORS.accent)
    love.graphics.print("PORTABLE HW", 10, 8)

    for i, label in ipairs(TABS) do
      local tx = 112 + (i - 1) * 76
      if i == state.tab then
        set_color(COLORS.accent)
        love.graphics.rectangle("fill", tx, 4, 70, 22, 3, 3)
        set_color(COLORS.bg)
      else
        set_color(COLORS.muted)
      end
      love.graphics.printf(label, tx, 8, 70, "center")
    end

    if state.tab == 1 then draw_tab_sys()
    elseif state.tab == 2 then draw_tab_pad()
    elseif state.tab == 3 then draw_tab_av()
    elseif state.tab == 4 then draw_tab_net() end

    -- Footer hint bar
    set_color(COLORS.panel)
    love.graphics.rectangle("fill", 0, LOGICAL_H - 24, LOGICAL_W, 24)
    set_color(COLORS.border)
    love.graphics.line(0, LOGICAL_H - 24, LOGICAL_W, LOGICAL_H - 24)
    love.graphics.setFont(state.smallFont)
    set_color(COLORS.muted)
    love.graphics.print("[L1/R1] Tab   [A/Z] Action   [X/C] Rumble   [Y/V] Panel   Hold SEL+STA or ESC: Quit", 10, LOGICAL_H - 18)
  end

  love.graphics.setCanvas()

  -- Scale 480x320 cleanly to desktop/handheld viewport
  local ww, wh = love.graphics.getDimensions()
  local scale = math.min(ww / LOGICAL_W, wh / LOGICAL_H)
  if scale >= 1 then
    local intScale = math.floor(scale)
    if ww == LOGICAL_W * intScale and wh == LOGICAL_H * intScale then
      scale = intScale
    end
  end
  local ox = math.floor((ww - LOGICAL_W * scale) / 2)
  local oy = math.floor((wh - LOGICAL_H * scale) / 2)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(state.canvas, ox, oy, 0, scale, scale)
end
