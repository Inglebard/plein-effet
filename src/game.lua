-- Plein Effet: rules and physics.
-- This module never draws anything, so it can be tested without a screen.
--
-- Coordinates: x and y are centred on the corridor axis (y points down), z is the
-- depth. z = 0 is the player's racket plane, z = game.D is the opponent's plane.
-- States: "menu" (attract mode), "serve", "play" and "wait" (short pause after a point).
local T = require("lang").get
local game = {}
local exp, abs, min, max, sqrt = math.exp, math.abs, math.min, math.max, math.sqrt
local function clamp(v, a, b) return max(a, min(b, v)) end
local function rnd(a, b) return a + love.math.random() * (b - a) end
local function sign(v) return v < 0 and -1 or 1 end
game.clamp = clamp

-- D corridor depth, F focal length, R ball radius, PW/PH racket half-size,
-- W/H corridor half-size (recomputed by main.lua to match the screen shape).
game.D, game.F, game.R, game.PW, game.PH, game.W, game.H = 6, 2.6, .11, .34, .25, 1.5, 1
-- One opponent per level; the names are keys of the language files.
local OPPONENTS = {"tetra", "octa", "cube", "prism", "hexa", "cubocta", "icosa", "dodeca", "stella", "tesseract"}
function game.opponentName() return T(OPPONENTS[game.level]) end

game.state, game.level, game.score, game.lives, game.hitsLeft, game.diff = "menu", 1, 0, 5, 3, 2
game.rally, game.clock, game.timer, game.message, game.flash = 0, 0, 0, "", 0
-- Player racket: position, smoothed velocity, last position and target.
game.p = {x=0, y=0, vx=0, vy=0, lx=0, ly=0, tx=0, ty=0}
-- Opponent: position, lagged view of the ball and hit flash.
game.ai = {x=0, y=0, fx=0, fy=0, hit=0}
-- Ball: position, velocity and curve acceleration.
game.b = {x=0, y=0, z=.11, vx=.5, vy=.3, vz=4, ax=0, ay=0}
-- Ball trail: fixed-size ring buffer, so that no memory is allocated per frame.
game.NT = 12
game.tx, game.ty, game.tz, game.tn, game.ti = {}, {}, {}, 0, 0
for i = 1, game.NT do game.tx[i], game.ty[i], game.tz[i] = 0, 0, 0 end
game.popups, game.burst = {}, 0
-- Hooks replaced by main.lua.
game.sound = function() end
game.gameOver = function() end

local p, ai, b = game.p, game.ai, game.b
-- Difficulty curves: the level sets the base, the threat setting scales it.
local function ballSpeed() return (4.6 + (game.level-1)*.42) * ({.85, 1, 1.18})[game.diff] * (1 + min(game.rally, 20)*.012) end
local function aiSpeed() return (1.2 + (game.level-1)*.4) * ({.85, 1, 1.15})[game.diff] end
local function aiLag() return (.28 - (game.level-1)*.019) * ({1.2, 1, .85})[game.diff] end

-- The ball leaves in the direction of the swipe, then curves back.
-- Everything scales with the ball speed so the curve keeps the same shape at every level.
-- Returns the swipe speed.
local function spin(vx, vy)
  local q = ballSpeed() / 4.6
  b.vx = b.vx + clamp(vx*.22, -1.5, 1.5)*q
  b.vy = b.vy + clamp(vy*.22, -1.2, 1.2)*q
  b.ax, b.ay = -clamp(vx*.75, -5.5, 5.5)*q*q, -clamp(vy*.75, -4.5, 4.5)*q*q
  return sqrt(vx*vx + vy*vy)
end
local function award(n, text)
  game.score = game.score + n
  if text then game.popups[#game.popups+1] = {x=b.x, y=b.y, t=0, text=text.." +"..n} end
end
function game.readyToServe()
  game.state, b.z, game.tn = "serve", game.R, 0
  b.vx, b.vy, b.vz, b.ax, b.ay = 0, 0, 0, 0, 0
end
-- Freeze the rally for s seconds with a message, then call onDone.
local function waitThen(s, text, onDone) game.state, game.timer, game.message, game.onDone = "wait", s, text, onDone end
function game.launch()
  if game.state ~= "serve" then return end
  game.state, game.rally, game.message = "play", 0, ""
  b.x, b.y, b.z, b.vx, b.vy, b.vz = p.x, p.y, game.R, 0, 0, ballSpeed()
  spin(p.vx, p.vy); game.sound("serve")
end
function game.newGame()
  game.level, game.score, game.lives, game.hitsLeft, game.clock, game.popups = 1, 0, 5, 3, 0, {}
  ai.x, ai.y, p.tx, p.ty = 0, 0, 0, 0
  game.readyToServe(); game.message = T"serve"
end

-- The ball got past the opponent: three hits destroy it.
local function opponentMissed()
  game.hitsLeft = game.hitsLeft - 1
  award(100, T"won"); game.sound("point")
  if game.hitsLeft > 0 then return waitThen(.9, T"impact", game.readyToServe) end
  local bonus = max(0, math.floor((90 - game.clock)*10 + .5))
  game.score = game.score + bonus
  if game.level == 10 then return waitThen(1.6, T"cleared", function() game.gameOver(true) end) end
  waitThen(2, T("destroyed", {name=game.opponentName()})..(bonus > 0 and " / "..T("bonus", {n=bonus}) or ""), function()
    game.level, game.hitsLeft, game.clock = game.level + 1, 3, 0
    game.readyToServe()
  end)
end

-- One physics step. dt must stay small (advance() splits longer frames).
function game.step(dt)
  local D, R, PW, PH, W, H = game.D, game.R, game.PW, game.PH, game.W, game.H
  local demo = game.state == "menu"
  -- Racket: self-playing in the menu, otherwise it eases towards the target.
  if demo then
    local k, a = 1 - exp(-dt*9), b.vz < 0 and 1 or .25
    p.x = p.x + (b.x*a + math.sin(game.clock*7)*.12 - p.x)*k
    p.y = p.y + (b.y*a - p.y)*k
  else
    p.tx, p.ty = clamp(p.tx, -W+PW, W-PW), clamp(p.ty, -H+PH, H-PH)
    local k = 1 - exp(-dt*28)
    p.x, p.y = p.x + (p.tx - p.x)*k, p.y + (p.ty - p.y)*k
  end
  -- Smoothed racket velocity: this is what gives the spin.
  local kv = 1 - exp(-dt*22)
  p.vx, p.vy = p.vx + ((p.x-p.lx)/dt - p.vx)*kv, p.vy + ((p.y-p.ly)/dt - p.vy)*kv
  p.lx, p.ly = p.x, p.y

  -- Opponent: tracks a delayed ball position at a limited speed, so curves beat it.
  local active = demo or game.state == "play"
  local outgoing = b.vz > 0 and active
  local kf = 1 - exp(-dt/aiLag())
  ai.fx, ai.fy = ai.fx + ((outgoing and b.x or 0) - ai.fx)*kf, ai.fy + ((outgoing and b.y or 0) - ai.fy)*kf
  local dx, dy = clamp(ai.fx, -W+PW, W-PW) - ai.x, clamp(ai.fy, -H+PH, H-PH) - ai.y
  local d = sqrt(dx*dx + dy*dy)
  if d > 1e-6 then
    local m = min(d, aiSpeed()*dt*(outgoing and 1 or .6))
    ai.x, ai.y = ai.x + dx/d*m, ai.y + dy/d*m
  end
  ai.hit, game.flash = max(0, ai.hit - dt*4), max(0, game.flash - dt*4)
  if game.state == "serve" then b.x, b.y = p.x, p.y return end
  if not active then return end

  -- Ball flight and wall bounces.
  b.vx, b.vy = b.vx + b.ax*dt, b.vy + b.ay*dt
  b.x, b.y, b.z = b.x + b.vx*dt, b.y + b.vy*dt, b.z + b.vz*dt
  if abs(b.x) > W-R then local s = sign(b.x); b.x, b.vx, b.ax = s*(W-R), -s*abs(b.vx), b.ax*.45; game.sound("wall") end
  if abs(b.y) > H-R then local s = sign(b.y); b.y, b.vy, b.ay = s*(H-R), -s*abs(b.vy), b.ay*.45; game.sound("wall") end

  if b.vz > 0 and b.z >= D-R then -- opponent plane
    b.z = D-R
    local ox, oy, n = b.x - ai.x, b.y - ai.y, game.level - 1
    if demo or (abs(ox) < PW+R*.7 and abs(oy) < PH+R*.7) then
      local q = .35 + n*.09
      ai.hit, b.vz = 1, -ballSpeed()
      b.vx, b.vy = ox*1.4 + rnd(-q, q), oy*1.4 + rnd(-q, q)*.8
      b.ax, b.ay = rnd(-1, 1)*n*.32, rnd(-1, 1)*n*.24
      game.sound("opponent")
    else opponentMissed() end
  elseif b.vz < 0 and b.z <= R then -- player plane
    b.z = R
    local ox, oy = b.x - p.x, b.y - p.y
    if demo or (abs(ox) < PW+R*.8 and abs(oy) < PH+R*.8) then
      game.flash, game.rally = 1, game.rally + 1
      b.vz, b.vx, b.vy = ballSpeed(), ox*1.3, oy*1.3
      local f = spin(p.vx, p.vy)
      if demo then return end
      if f > 4.5 then award(50, T"shot_full_spin")
      elseif f > 1.8 then award(20, T"shot_spin")
      elseif sqrt(ox*ox + oy*oy) < .11 then award(25, T"shot_center")
      else award(10) end
      game.sound(f > 4.5 and "spin" or "hit")
    else
      game.lives = game.lives - 1; game.sound("miss")
      if game.lives > 0 then waitThen(.9, T"contact_lost", game.readyToServe)
      else waitThen(1.2, T"no_balls", function() game.gameOver(false) end) end
    end
  end
end

-- Advance the whole game by one frame.
function game.advance(dt)
  game.burst = game.state == "wait" and game.burst + dt or 0
  if game.state == "play" or game.state == "menu" then game.clock = game.clock + dt end
  local n = math.ceil(dt/.004)
  for _ = 1, n do game.step(dt/n) end
  if game.state == "wait" then
    game.timer = game.timer - dt
    if game.timer <= 0 then game.message = ""; game.onDone() end
  end
  if game.state == "play" or game.state == "menu" then
    game.ti = game.ti % game.NT + 1
    game.tx[game.ti], game.ty[game.ti], game.tz[game.ti] = b.x, b.y, b.z
    if game.tn < game.NT then game.tn = game.tn + 1 end
  end
  for i = #game.popups, 1, -1 do
    game.popups[i].t = game.popups[i].t + dt
    if game.popups[i].t > 1 then table.remove(game.popups, i) end
  end
end
return game
