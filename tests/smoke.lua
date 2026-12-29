-- Smoke test, appended to main.lua by tests/run.sh.
-- Plays through every part of the game with simulated input, then quits.
-- Any Lua error ends the process with exit code 1.
local game = require "game"
local w, h = os.getenv("TEST_SIZE"):match("(%d+)x(%d+)")

function love.errorhandler(message)
  print(debug.traceback("TEST FAILED: "..tostring(message), 2))
  return function() return 1 end
end

local realLoad, realUpdate = love.load, love.update
function love.load(...)
  love.window.setMode(tonumber(w), tonumber(h), {vsync=0})
  realLoad(...)
end

local stickX = 0
ReadPads = function() return stickX, 0, 0, 0, false end
local function press(button) love.gamepadpressed(nil, button) end
local function shot(name) love.graphics.captureScreenshot(name..".png") end
-- Puts the ball where the opponent (or the player) cannot reach it.
local function beatOpponent()
  local b = game.b
  game.ai.x, game.ai.fx = -.6, -.6
  b.x, b.y, b.z, b.vx, b.vy, b.vz, b.ax, b.ay = game.W*.65, .3, game.D-.2, 0, 0, 4, 0, 0
  game.state = "play"
end
local function missBall()
  local b = game.b
  b.x, b.y, b.z, b.vx, b.vz, b.ax, b.ay = game.W*.85, 0, .3, 0, -4, 0, 0
  stickX, game.state = -1, "play"
end

-- Records every text drawn, to catch a label changed by mistake.
local seen, realPrint = {}, love.graphics.print
love.graphics.print = function(text, ...) seen[text] = true; realPrint(text, ...) end

-- Each step waits for some simulated seconds, then runs.
local steps = {
  {.5, function() shot("menu") end},
  {.1, function() press("a"); assert(game.state == "serve", "the game did not start") end},
  {.1, function() stickX = .8 end},
  {.05, function() press("a"); assert(game.state == "play", "serve failed") end},
  {.35, function() shot("play"); stickX = 0 end},
  {.1, function() press("start") end},
  {.1, function() shot("pause"); press("start") end},
}
for level = 1, 10 do
  steps[#steps+1] = {.1, function() assert(game.level == level, "wrong level"); game.hitsLeft = 1; beatOpponent() end}
  steps[#steps+1] = {2.4, function() end}
end
for _, step in ipairs{
  {.1, function() assert(game.state == "menu" and game.score > 0, "no victory"); shot("victory") end},
  -- Change every option, then change it back.
  {.1, function() for _ = 1, 6 do press("dpdown"); press("dpright"); press("dpleft") end; press("dpdown"); press("dpdown") end},
  {.1, function() press("a"); assert(game.state == "serve", "no replay"); game.lives = 1; missBall() end},
  {1.6, function() assert(game.state == "menu", "no game over") end},
  {.2, function()
    for _, label in ipairs{"Plein effet", "Pause", "Couloir dégagé", "Partie terminée", "JOUER", "QUITTER", "10. TESSERACT"} do
      assert(seen[label], "text never shown: "..label)
    end
    assert(love.filesystem.getInfo("settings.txt"), "settings not saved")
  end},
  -- Every language: all the characters must exist in the fonts.
  {.1, function()
    for _, code in ipairs(Lang.list) do
      setLanguage(code)
      for line in love.filesystem.lines("lang-en.txt") do
        local key = line:match("^([%w_]+)%s*=")
        if key then assert(F1:hasGlyphs(T(key)) and F2:hasGlyphs(T(key)), code..": character missing from the fonts in "..key) end
      end
    end
    setLanguage("en")
  end},
  {.2, function() assert(seen["PLAY AGAIN"], "English menu not shown"); shot("english") end},
  {.1, function() press("a"); press("a") end},
  {.2, function() shot("english-play") end},
  {.2, function()
    print("SMOKE TEST OK "..w.."x"..h)
    love.event.quit(0)
  end},
} do steps[#steps+1] = step end

local clock = 0
function love.update(dt)
  dt = 1/60 -- simulated time: the test does not depend on the machine speed
  realUpdate(dt)
  clock = clock + dt
  if steps[1] and clock >= steps[1][1] then
    clock = 0
    table.remove(steps, 1)[2]()
  end
end
