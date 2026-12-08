function love.conf(t)
  t.identity = "portable_hw_inspector"
  t.version = "11.5"
  t.console = false

  local scale = math.max(1, math.floor(tonumber(os.getenv("PORTABLE_WINDOW_SCALE") or "1") or 1))
  t.window.title = "Portable · RG351P HW Inspector (480x320)"
  t.window.width = 480 * scale
  t.window.height = 320 * scale
  t.window.resizable = true
  t.window.minwidth = 480
  t.window.minheight = 320
  t.window.vsync = 1

  t.modules.audio = true
  t.modules.graphics = true
  t.modules.joystick = true
  t.modules.keyboard = true
  t.modules.sound = true
  t.modules.timer = true
  t.modules.physics = false
  t.modules.video = false
end
