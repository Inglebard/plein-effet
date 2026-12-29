-- LÖVE configuration.
function love.conf(t)
  t.identity = "pleineffet"
  t.version = "11.5"
  t.window.title = "Plein effet"
  -- Set PLEINEFFET_WINDOWED=1 to play in a window on a desktop computer.
  local windowed = os.getenv("PLEINEFFET_WINDOWED") ~= nil
  t.window.fullscreen = not windowed
  -- 0 means "size of the screen": never assume the resolution of the handheld.
  t.window.width = windowed and 960 or 0
  t.window.height = windowed and 640 or 0
  t.window.fullscreentype = "desktop"
  t.window.vsync = 1
  -- Unused modules.
  t.modules.physics = false
  t.modules.video = false
  t.modules.touch = false
end
