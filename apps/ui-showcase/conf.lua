function love.conf(t)
  t.identity = "portable_ui_showcase"
  t.version = "11.5"
  t.console = false

  local scale = math.max(1, math.floor(tonumber(os.getenv("PORTABLE_WINDOW_SCALE") or "2") or 2))
  t.window.title = "Portable SDK · Adaptive UI, Themes & Input Remapper"
  t.window.width = 480 * scale
  t.window.height = 320 * scale
  t.window.resizable = true
  t.window.minwidth = 480
  t.window.minheight = 320
  t.window.vsync = 1

  t.modules.physics = false
  t.modules.video = false
end
