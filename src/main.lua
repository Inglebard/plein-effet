-- Plein Effet: input, sound, menus and rendering.
--
-- Rendering is built for weak handheld GPUs: the scenery is drawn once into a
-- canvas, and every moving line of the frame goes into a few sprite batches.
local game = require "game"
local Lang = require "lang"
local T = Lang.get
local G, clamp = love.graphics, game.clamp
local sin, cos, sqrt, atan2, abs, min, max, floor, PI = math.sin, math.cos, math.sqrt, math.atan2, math.abs, math.min, math.max, math.floor, math.pi
local LW, LH, U, HUD_H, TELE_H   -- screen size, UI unit (1 = 480 px high), bar heights
local S, CX, CY                  -- corridor scale and centre, in pixels
local F1, F2, F3, T1             -- fonts: title, menu, small, messages
local settings = {diff=2, stick=1, sound=1, best=0, crt=1, tele=1, lang=""}
local paused, row, summary, lastInput = false, 1, nil, "dpad"
local held = {}                  -- keyboard keys currently down
local resize, setLanguage        -- defined below

---------------------------------------------------------------- settings

local OLD_KEYS = {son="sound", record="best"} -- names used by the first releases
local function loadSettings()
  local t = love.filesystem.read("settings.txt") or love.filesystem.read("reglages.txt")
  if t then for k, v in t:gmatch("(%w+)=([%w_-]+)") do
    k = OLD_KEYS[k] or k
    if k == "lang" then settings.lang = v
    elseif settings[k] then settings[k] = tonumber(v) or settings[k] end
  end end
  -- The first releases were in French only: keep French for their players.
  if settings.lang == "" then settings.lang = t and "fr" or Lang.system() end
  settings.diff, settings.stick, settings.sound = clamp(settings.diff,1,3), clamp(settings.stick,1,2), clamp(settings.sound,0,1)
  settings.crt, settings.tele = clamp(settings.crt,0,1), clamp(settings.tele,0,1)
end
local function saveSettings()
  local t = {}
  for k, v in pairs(settings) do t[#t+1] = k.."="..v end
  love.filesystem.write("settings.txt", table.concat(t, "\n"))
end

---------------------------------------------------------------- sound
-- Every sound is synthesised at start-up; the game ships no audio file.
local sounds = {}
local function note(f, d, shape, vol)
  local N, r = math.floor(22050*d), 22050
  local sd, ph = love.sound.newSoundData(N, r, 16, 1), 0
  for i = 0, N-1 do
    local t = i/N
    ph = ph + f*(1 - .3*t)/r
    local x = ph % 1
    local v = shape == "saw" and 2*x-1 or (x < .5 and .45 or -.45)
    sd:setSample(i, v*vol*(1-t)^2*math.min(1, i/60))
  end
  return love.audio.newSource(sd)
end
local function loadSounds()
  if not love.audio then return end
  local ok = pcall(function()
    sounds = {serve=note(420,.1,"",.4), wall=note(230,.06,"",.25), opponent=note(310,.09,"",.35), hit=note(440,.1,"",.45),
      spin=note(600,.16,"",.5), point=note(700,.35,"",.45), miss=note(130,.4,"saw",.3), menu=note(520,.05,"",.25)}
  end)
  if not ok then sounds = {} end
end
local function playSound(n) local s = sounds[n]; if s and settings.sound == 1 then s:stop(); s:play() end end
game.sound = function(n) if game.state ~= "menu" then playSound(n) end end


---------------------------------------------------------------- menu
local DIFF, STICK = {"threat_low", "threat_normal", "threat_high"}, {"stick_direct", "stick_glide"}
local function yesNo(v) return v == 1 and T"yes" or T"no" end
-- Rows of the current menu: label, action, value.
local function menuRows()
  local t = {}
  t[1] = {T(paused and "resume" or summary and "play_again" or "play"), "go"}
  if not paused then t[#t+1] = {T"threat", "diff", T(DIFF[settings.diff])} end
  t[#t+1] = {T"stick", "stick", T(STICK[settings.stick])}
  t[#t+1] = {T"sound", "sound", yesNo(settings.sound)}
  t[#t+1] = {T"crt", "crt", yesNo(settings.crt)}
  t[#t+1] = {T"telemetry", "tele", yesNo(settings.tele)}
  t[#t+1] = {T"language", "lang", T"language_name"}
  if paused then t[#t+1] = {T"abandon", "stop"} end
  t[#t+1] = {T"quit", "quit"}
  return t
end
local function inMenu() return paused or game.state == "menu" end
local function pauseGame() if not inMenu() then paused, row = true, 1 end end
game.gameOver = function(won)
  local isBest = game.score > settings.best
  if isBest then settings.best = game.score; saveSettings() end
  summary = {won=won, isBest=isBest} -- worded by summaryText, in the current language
  game.state, game.message, row = "menu", "", 1
  if game.b.vz == 0 then game.b.vz = 4 end
end
local function change(dir)
  local q = menuRows()[row][2]
  if q == "diff" then settings.diff = (settings.diff - 1 + dir) % 3 + 1
  elseif q == "stick" then settings.stick = 3 - settings.stick
  elseif q == "sound" then settings.sound = 1 - settings.sound
  elseif q == "crt" then settings.crt = 1 - settings.crt
  elseif q == "tele" then settings.tele = 1 - settings.tele; resize()
  elseif q == "lang" then
    local i = 1
    for n, code in ipairs(Lang.list) do if code == settings.lang then i = n end end
    setLanguage(Lang.list[(i - 1 + dir) % #Lang.list + 1])
  else return end
  playSound("menu"); saveSettings()
end
local function confirm()
  local q = menuRows()[row][2]
  if q == "go" then
    if paused then paused = false else game.diff = settings.diff; summary = nil; game.newGame() end
  elseif q == "stop" then paused = false; game.message = ""; game.gameOver(false)
  elseif q == "quit" then love.event.quit()
  else change(1) end
end
local function moveRow(d) local n = #menuRows(); row = (row - 1 + d) % n + 1; playSound("menu") end


---------------------------------------------------------------- controls
-- All face buttons confirm: A and B are swapped on some devices.
local PAD = {a="ok", b="ok", x="ok", y="ok", start="start", dpup="up", dpdown="down", dpleft="left", dpright="right"}
local KEYS = {["return"]="ok", space="ok", escape="start", p="start", up="up", down="down", left="left", right="right"}
local function action(a)
  if not a then return end
  if inMenu() then
    if a == "up" then moveRow(-1) elseif a == "down" then moveRow(1)
    elseif a == "left" then change(-1) elseif a == "right" then change(1)
    elseif a == "ok" then confirm() elseif a == "start" and paused then paused = false end
  elseif a == "ok" then game.launch()
  elseif a == "start" then pauseGame() end
end
function love.gamepadpressed(_, k) action(PAD[k]) end
function love.keypressed(k, _, rep) if not rep then held[k] = true; action(KEYS[k]) end end
function love.keyreleased(k) held[k] = nil end
local stickReady = true
-- The left stick also moves through the menus.
function love.gamepadaxis(_, axis, v)
  if axis ~= "lefty" and axis ~= "leftx" or not inMenu() then return end
  if math.abs(v) < .3 then stickReady = true
  elseif math.abs(v) > .6 and stickReady then
    stickReady = false
    if axis == "lefty" then moveRow(v > 0 and 1 or -1) else change(v > 0 and 1 or -1) end
  end
end
function love.focus(f) if not f then pauseGame() end end


-- Cached list, so that reading the pads allocates nothing.
local pads = {}
local function listPads() pads = love.joystick.getJoysticks() end
love.joystickadded, love.joystickremoved = listPads, listPads
-- Returns the stick (whichever is pushed further), the d-pad and the "fast" button.
-- Global so that the tests can replace it.
function ReadPads()
  local sx, sy, dx, dy, fast = 0, 0, 0, 0, false
  for i = 1, #pads do local m = pads[i]; if m:isConnected() and m:isGamepad() then
    local x, y = m:getGamepadAxis("leftx"), m:getGamepadAxis("lefty")
    if x*x + y*y > sx*sx + sy*sy then sx, sy = x, y end
    x, y = m:getGamepadAxis("rightx"), m:getGamepadAxis("righty")
    if x*x + y*y > sx*sx + sy*sy then sx, sy = x, y end
    if m:isGamepadDown("dpleft") then dx = -1 elseif m:isGamepadDown("dpright") then dx = 1 end
    if m:isGamepadDown("dpup") then dy = -1 elseif m:isGamepadDown("dpdown") then dy = 1 end
    if m:isGamepadDown("leftshoulder") or m:isGamepadDown("rightshoulder") then fast = true end
  end end
  return sx, sy, dx, dy, fast
end
-- Turns the inputs into a racket target.
local function aim(dt)
  local sx, sy, dx, dy, fast = ReadPads()
  if held.left then dx = -1 elseif held.right then dx = 1 end
  if held.up then dy = -1 elseif held.down then dy = 1 end
  fast = fast or held.lshift
  local p, l = game.p, math.sqrt(sx*sx + sy*sy)
  if l > .15 then
    local k = (l - .15)/.85/l*1.25 -- dead zone, then full travel before the stop
    sx, sy = clamp(sx*k, -1, 1), clamp(sy*k, -1, 1)
    lastInput = "stick"
  else sx, sy = 0, 0 end
  if dx ~= 0 or dy ~= 0 then lastInput = "dpad" end
  if lastInput == "stick" and settings.stick == 1 then
    p.tx, p.ty = sx*(game.W - game.PW), sy*(game.H - game.PH)
  else
    local v = fast and 6.5 or 3.2
    p.tx, p.ty = p.tx + (dx*v + sx*6.5)*dt, p.ty + (dy*v + sy*5.5)*dt
    p.tx, p.ty = clamp(p.tx, game.PW-game.W, game.W-game.PW), clamp(p.ty, game.PH-game.H, game.H-game.PH)
  end
end

local elapsed = 0
function love.update(dt)
  if dt > 1 then pauseGame() end -- back from sleep
  dt = math.min(dt, .05)
  if paused then love.timer.sleep(.03) return end -- let the CPU rest
  if dt <= 0 then return end
  elapsed = elapsed + dt
  if game.state ~= "menu" then aim(dt) end
  game.advance(dt)
end


---------------------------------------------------------------- line renderer
-- Every glowing line is one stretched sprite whose texture holds the glow profile,
-- so a full frame of neon lines costs one draw call and no blur.
local crtShader          -- image x scanlines; nil if the driver refuses it
local lineTex, batch, bgBatch, background, scene, scanlines, hud, hudKey
local GLOW = 7.5         -- glow width relative to the line width
local lineScale = 1      -- lines get thicker above 480p, never thinner below
local gain, target = 1    -- brightness factor and sprite batch being filled
local function ink(r, g, b, a) target:setColor(r, g, b, (a or 1)*gain) end
local VR,VG,VB = 77/255, 1, 154/255      -- phosphor green
local AR,AG,AB = 1, 181/255, 46/255      -- amber
local GR,GG,GB = 201/255, 1, 240/255     -- ice white
local RR,RG,RB = 1, 106/255, 74/255      -- alert red
local function seg(x1, y1, x2, y2, w)
  local dx, dy = x2-x1, y2-y1
  local l = sqrt(dx*dx + dy*dy)
  if l > .01 then target:add(x1, y1, atan2(dy, dx), l/4, w*lineScale*GLOW/16, 0, 8) end
end
-- Perspective projection: screen x, screen y and scale.
local function P(x, y, z) local k = game.F/(game.F+z); return CX + x*S*k, CY + y*S*k, k end
local function seg3(x1,y1,z1, x2,y2,z2, w) local a,b = P(x1,y1,z1); local c,d = P(x2,y2,z2); seg(a,b,c,d,w) end
local NC, UC, US = 20, {}, {}
for i = 0, NC do UC[i], US[i] = cos(i/NC*2*PI), sin(i/NC*2*PI) end
local function ellipse(x, y, rx, ry, w, i0, i1)
  for i = i0 or 0, (i1 or NC)-1 do seg(x+UC[i]*rx, y+US[i]*ry, x+UC[i+1]*rx, y+US[i+1]*ry, w) end
end
-- Frame with cut corners.
local function octo(x, y, w, h, e, t)
  local a, b, c, d = x-w, x+w, y-h, y+h
  seg(a+e,c,b-e,c,t); seg(b-e,c,b,c+e,t); seg(b,c+e,b,d-e,t); seg(b,d-e,b-e,d,t)
  seg(b-e,d,a+e,d,t); seg(a+e,d,a,d-e,t); seg(a,d-e,a,c+e,t); seg(a,c+e,a+e,c,t)
end


---------------------------------------------------------------- polyhedra (built once)
-- Vertices come from their usual coordinates; edges are the pairs of vertices at the
-- shortest distance (times sqrt 2 for the stella octangula). The tesseract is 4D.
local SOLIDS = {}
do
  local f = 1.618034
  local function signs(n) local t = {}; for i = 0, 2^n-1 do local v = {}; for k = 0, n-1 do v[k+1] = floor(i/2^k)%2 == 1 and 1 or -1 end; t[#t+1] = v end; return t end
  local function cyc(t, a, b, c) t[#t+1] = {a,b,c}; t[#t+1] = {b,c,a}; t[#t+1] = {c,a,b} end
  local function prism(n) local t = {}; for h = -.5, .5 do for i = 1, n do local a, r = i*2*PI/n, .5/sin(PI/n); t[#t+1] = {r*cos(a), h, r*sin(a)} end end; return t end
  local tetra, octa, cubo, ico, dode = {}, {}, {}, {}, signs(3)
  for _, v in ipairs(signs(3)) do if v[1]*v[2]*v[3] > 0 then tetra[#tetra+1] = v end end
  cyc(octa, 1,0,0); cyc(octa, -1,0,0)
  for _, v in ipairs(signs(2)) do cyc(cubo, v[1],v[2],0); cyc(ico, 0,v[1],v[2]*f); cyc(dode, 0,v[1]/f,v[2]*f) end
  for n, V in ipairs{tetra, octa, signs(3), prism(3), prism(6), cubo, ico, dode, signs(3), signs(4)} do
    local function dist(a, b) local s = 0; for i = 1, #a do s = s + (a[i]-b[i])^2 end; return sqrt(s) end
    local m, r, E = 9, 0, {}
    for i = 1, #V do local z = {}; for k = 1, #V[i] do z[k] = 0 end; r = max(r, dist(V[i], z)); for j = i+1, #V do m = min(m, dist(V[i], V[j])) end end
    if n == 9 then m = m*sqrt(2) end
    for i = 1, #V do for j = i+1, #V do if abs(dist(V[i], V[j]) - m) < .01 then E[#E+1] = i; E[#E+1] = j end end end
    for _, v in ipairs(V) do for k = 1, #v do v[k] = v[k]/r end end
    SOLIDS[n] = {v=V, e=E}
  end
end
local QX, QY = {}, {} -- projected vertices, reused every frame
for i = 1, 20 do QX[i], QY[i] = 0, 0 end


---------------------------------------------------------------- static scenery
local PX, PY, PR -- planet centre and radius
local function buildScenery()
  local W, H, D, N, c = game.W, game.H, game.D, 12, .26
  local ox, oy = {-W+c, W-c, W, W, W-c, -W+c, -W, -W}, {-H, -H, -H+c, H-c, H, H, H-c, -H+c}
  target, gain = bgBatch, 1; target:clear()
  for i = N, 0, -1 do
    local z, z2 = i*D/N, (i+1)*D/N
    local v, major = 1 - .72*(i/N)^.7, i%3 == 0
    ink(VR, VG, VB, v*(major and .95 or .45))
    for k = 1, 8 do local n = k%8+1; seg3(ox[k],oy[k],z, ox[n],oy[n],z, major and 1.7 or 1) end
    if i < N then
      ink(VR, VG, VB, v*.75); for k = 1, 8 do seg3(ox[k],oy[k],z, ox[k],oy[k],z2, 1.1) end
      ink(VR, VG, VB, v*.45)
      local a, b = z+.09, z2-.09
      for s = -W, W, 2*W do
        if i%3 == 1 then
          seg3(s,-.45*H,a, s,.62*H,a, 1); seg3(s,.62*H,a, s,.62*H,b, 1); seg3(s,.62*H,b, s,-.45*H,b, 1); seg3(s,-.45*H,b, s,-.45*H,a, 1); seg3(s,.08*H,a, s,.08*H,b, 1)
        elseif i%3 == 2 then seg3(s,-H+c,z, s,H-c,z2, 1); seg3(s,H-c,z, s,-H+c,z2, 1)
        else for k = -2, 2 do seg3(s,k*.13*H,a, s,k*.13*H,b, 1) end end
      end
      ink(VR, VG, VB, v*.38)
      for k = -3, 3 do seg3(k*W*.21,H,z, k*W*.21,H,z2, 1) end
      seg3(-W+c,H,(z+z2)/2, W-c,H,(z+z2)/2, 1)
      for k = -1, 1, 2 do seg3(k*.3*W,-H,z, k*.3*W,-H,z2, 1); seg3(k*.22*W,-H,z, k*.22*W,-H,z2, 1) end
    end
  end
  local k; PX, PY, k = P(-.35*W, .1*H, D); PR = S*k*.62
  ink(VR, VG, VB, .32); ellipse(PX, PY, PR, PR, 1)
  for i = 1, 5 do local r = sin(i*PI/6)*PR; ellipse(PX, PY+cos(i*PI/6)*PR*.95, r, r*.24, 1, 0, NC/2) end
  local x0, y0 = P(-W,-H,D); local x1, y1 = P(W,H,D)
  G.setCanvas(background); G.setScissor(); G.clear(2/255, 10/255, 6/255, 1)
  G.setBlendMode("add"); G.setColor(1,1,1); G.draw(bgBatch)
  for i = 0, 33 do
    local x, y = x0 + (i*.6180339%1)*(x1-x0), y0 + (i*.7548777%1)*(y1-y0)
    if (x-PX)^2 + (y-PY)^2 > PR*PR then G.setColor(VR, VG, VB, .25+(i%4)*.15); G.rectangle("fill", x, y, 1.5, 1.5) end
  end
  G.setBlendMode("alpha"); G.setFont(F3); G.setColor(VR, VG, VB, .5)
  for i = 0, 6, 3 do local x, y, q = P(-W+c, H, i*D/N); G.print(("Z%02d"):format(i*D/N*10), x+6*q, y - 20*U*q, 0, q, q) end
  G.setCanvas()
end


---------------------------------------------------------------- moving objects
-- Only the meridians turn; the rest of the planet is part of the scenery.
local function planet()
  ink(VR, VG, VB, .3)
  for k = 0, 4 do
    local m = (elapsed*.12 + k*PI/5) % PI
    local w = cos(m)*PR
    for i = -5, 4 do seg(PX+UC[(i+20)%20]*w, PY+US[(i+20)%20]*PR, PX+UC[(i+21)%20]*w, PY+US[(i+21)%20]*PR, 1) end
  end
end
local function opponent()
  local ai, solid = game.ai, SOLIDS[game.level]
  local x, y, k = P(ai.x, ai.y, game.D)
  local w, h = game.PW*S*k, game.PH*S*k
  local wasHit = game.state == "wait" and game.b.vz > 0
  local destroyed = wasHit and game.hitsLeft == 0
  local r, g, b = GR, GG, GB; if wasHit then r, g, b = RR, RG, RB end
  if not destroyed then ink(r, g, b, .75 + ai.hit*.25); octo(x, y, w, h, h*.45, 1.6) end
  ink(r, g, b, (destroyed and clamp(1.3 - game.burst, 0, 1) or 1)*min(1, 13/#solid.e + .35))
  local s = h*(.86 + ai.hit*.25)
  local c1, s1, c2, s2 = cos(elapsed*1.1), sin(elapsed*1.1), cos(.5+elapsed*.4), sin(.5+elapsed*.4)
  local c3, s3 = cos(elapsed*.9), sin(elapsed*.9)
  local V, E = solid.v, solid.e
  for i = 1, #V do
    local v = V[i]; local a, b1, c, d, m = v[1], v[2], v[3], v[4], 1
    if d then a, d = a*c3 - d*s3, a*s3 + d*c3; m = 1.76/(2.1-d); a, b1, c = a*m, b1*m, c*m end
    a, c = a*c1 - c*s1, a*s1 + c*c1
    b1, c = b1*c2 - c*s2, b1*s2 + c*c2
    m = 3/(3+c)*s; QX[i], QY[i] = x + a*m, y + b1*m
  end
  for n = 1, #E, 2 do
    local i, j = E[n], E[n+1]
    local dx, dy = 0, 0
    if destroyed then local q = game.burst*(3 + n%3); dx, dy = ((QX[i]+QX[j])/2-x)*q, ((QY[i]+QY[j])/2-y)*q end
    seg(QX[i]+dx, QY[i]+dy, QX[j]+dx, QY[j]+dy, 1.15)
  end
end
-- Guide lines from the ball to the floor and the nearest wall, then the trail.
local function ballGuides()
  local b, n = game.b, game.tn
  local x, y, k = P(b.x, b.y, b.z)
  local r = game.R*S*k
  local _, ys = P(b.x, game.H, b.z); local xm = P(b.x < 0 and -game.W or game.W, b.y, b.z)
  ink(AR, AG, AB, .4); seg(x, y+r, x, ys, 1); seg(x + (xm < x and -r or r), y, xm, y, 1)
  local px, py
  for i = 1, n do
    local q = (game.ti - n + i - 1) % game.NT + 1
    local ax, ay = P(game.tx[q], game.ty[q], game.tz[q])
    if px then ink(AR, AG, AB, i/n); seg(px, py, ax, ay, 1.5 + 2.5*i/n) end
    px, py = ax, ay
  end
end
-- Wireframe globe drawn at its real depth: in front of the scenery and the opponent,
-- behind the racket. The halo is a precomputed image.
local halo, ballBatch, racketBatch
local function globe(x, y, r, nm, np, w)
  local a = elapsed*2.2
  local ci, si, ct, st = cos(.45), sin(.45), cos(-.35), sin(-.35) -- tilted axis
  local steps = 16
  local function arc(n, isMeridian, v)
    local ox, oy, oz
    for i = 0, steps do
      local t, X, Y, Z = i/steps*2*PI, 0, 0, 0
      if isMeridian then local c = cos(t); X, Y, Z = c*cos(v), sin(t), c*sin(v)
      else X, Y, Z = cos(t)*cos(v), sin(v), sin(t)*cos(v) end
      Y, Z = Y*ci - Z*si, Y*si + Z*ci
      X, Y = X*ct - Y*st, X*st + Y*ct
      if ox then
        if oz + Z <= 0 then ink(1, .84, .42, 1) else ink(1, .5, .08, .38) end -- bright front, dim back
        seg(x+ox*r, y+oy*r, x+X*r, y+Y*r, w)
      end
      ox, oy, oz = X, Y, Z
    end
  end
  for k = 0, nm-1 do arc(k, true, a + k*PI/nm) end
  for k = 1, np do arc(k, false, -PI/2 + k*PI/(np+1)) end
end
local function drawBall()
  local b = game.b
  local x, y, k = P(b.x, b.y, b.z)
  local r = max(game.R*S*k*1.12, 9.5*U) -- stays readable at the far end
  G.setColor(1, 1, 1); G.draw(halo, x, y, 0, r/32, r/32, 128, 128)
  target, gain = ballBatch, 1; ballBatch:clear()
  if r < 13*U then globe(x, y, r, 3, 3, .8) elseif r < 19*U then globe(x, y, r, 4, 5, .9) else globe(x, y, r, 6, 7, 1) end
  ink(1, .8, .35, 1); ellipse(x, y, r, r, clamp(r/lineScale*.09, 1.5, 3))
  G.setBlendMode("add"); G.setColor(1, 1, 1); G.draw(ballBatch); G.setBlendMode("alpha")
end
local function loadBall()
  local d = love.image.newImageData(256, 256) -- ball radius 32 px, halo up to four radii
  d:mapPixel(function(px, py)
    local q = sqrt((px+.5-128)^2 + (py+.5-128)^2)/32
    if q < 1 then return .2 + .25*q^4, .08 + .12*q^4, 0, .85 end
    local e = q - 1
    return 1, .55 + .15*math.exp(-e*4), .06, clamp((.85*math.exp(-e*3.2) + .6*math.exp(-e*.85))*clamp((4-q)/1.5, 0, 1), 0, 1)
  end)
  halo = G.newImage(d, {mipmaps=true}); halo:setFilter("linear", "linear")
  ballBatch, racketBatch = G.newSpriteBatch(lineTex, 300, "stream"), G.newSpriteBatch(lineTex, 60, "stream")
end

local function racket()
  local p = game.p
  local x, y = P(p.x, p.y, 0)
  local w, h, r = game.PW*S, game.PH*S, S*.11
  if game.state == "wait" and game.b.vz < 0 then ink(RR, RG, RB, 1) else ink(VR, VG, VB, 1) end
  octo(x, y, w, h, h*.3, 2.5 + game.flash*2)
  ink(VR, VG, VB, .4); ellipse(x, y, r, r, 1)
  seg(x-w, y, x-r*1.5, y, 1.1); seg(x+w, y, x+r*1.5, y, 1.1); seg(x, y-h, x, y-r*1.5, 1.1); seg(x, y+h, x, y+r*1.5, 1.1)
  local v = sqrt(p.vx*p.vx + p.vy*p.vy)
  if v > 1.8 and game.state ~= "menu" then
    local m = min(v, 8)/8*w*.9/v
    if v > 4.5 then ink(AR, AG, AB, 1) else ink(GR, GG, GB, 1) end
    seg(x, y, x+p.vx*m, y+p.vy*m, 2.2)
  end
end

-- Ball, then racket: the tinted glass and the green lines cover the ball.
local glass = {}
for i = 1, 16 do glass[i] = 0 end
local function foreground()
  G.setBlendMode("alpha")
  drawBall()
  local x, y = P(game.p.x, game.p.y, 0)
  local w, h = game.PW*S, game.PH*S
  local e = h*.3
  glass[1],glass[2],glass[3],glass[4],glass[5],glass[6],glass[7],glass[8] = x-w+e,y-h, x+w-e,y-h, x+w,y-h+e, x+w,y+h-e
  glass[9],glass[10],glass[11],glass[12],glass[13],glass[14],glass[15],glass[16] = x+w-e,y+h, x-w+e,y+h, x-w,y+h-e, x-w,y-h+e
  G.setColor(.04, .3, .16, .06 + game.flash*.2); G.polygon("fill", glass)
  target, gain = racketBatch, 1; racketBatch:clear()
  racket()
  G.setColor(1, 1, 1); G.draw(racketBatch)
end


---------------------------------------------------------------- telemetry
local BX, BW, BY, BH = {}, 0, 0, 0
local wave, no = {}, 0 -- ring buffer: racket to ball offset
for i = 1, 80 do wave[i] = 0 end
local tv, te, td, tt = "", "", "", 1
-- Top or side view: n box index, a axis name, T trail, L corridor and d racket half-size.
local function trackView(n, a, T, L, d)
  local b, mid = game.b, BY + BH/2
  local x, e = BX[n], BH/2/L
  ink(VR, VG, VB, 1); seg(x+3, mid+(game.p[a]-d)*e, x+3, mid+(game.p[a]+d)*e, 1.6)
  ink(GR, GG, GB, 1); seg(x+BW-3, mid+(game.ai[a]-d)*e, x+BW-3, mid+(game.ai[a]+d)*e, 1.6)
  ink(AR, AG, AB, 1)
  local z = x+3 + clamp(b.z, 0, game.D)/game.D*(BW-6)
  local y = mid + b[a]*e
  if game.tn > 1 then local q = (game.ti - game.tn) % game.NT + 1; seg(x+3 + game.tz[q]/game.D*(BW-6), mid + T[q]*e, z, y, 1) end
  seg(z-2.5, y, z+2.5, y, 3)
end
local function telemetry()
  trackView(1, "x", game.tx, game.W, game.PW); trackView(2, "y", game.ty, game.H, game.PH)
  ink(AR, AG, AB, .9)
  local mid, e = BY+BH/2, BH/2/game.W*.9
  for i = 1, 79, 2 do
    local a, b = wave[(no+i-1)%80+1], wave[(no+min(i+1, 79))%80+1]
    seg(BX[3]+(i-1)/80*BW, mid+clamp(a*e, -BH/2, BH/2), BX[3]+(i+1)/80*BW, mid+clamp(b*e, -BH/2, BH/2), 1)
  end
end


---------------------------------------------------------------- HUD
-- Prints a text on one line, squeezed if it is wider than w: translations vary in length.
local function fit(t, x, y, w, align)
  local tw = G.getFont():getWidth(t)
  local s = min(1, w/tw)
  local free = w - tw*s
  G.print(t, x + (align == "center" and free/2 or align == "right" and free or 0), y, 0, s, 1)
end
-- Drawn into its own canvas, and only when a value changes.
local function drawHud()
  local key = game.score*1000 + game.lives*100 + game.hitsLeft*10 + game.level*1e8
  if key == hudKey then return end
  hudKey = key
  G.setCanvas(hud); G.clear(2/255, 10/255, 6/255, 1); G.setBlendMode("alpha")
  local y = (HUD_H - F2:getHeight())/2
  local function txt(t, x, w, r, g, b) G.setFont(F2); G.setColor(r, g, b); fit(t, x, y, w); return x + min(w, F2:getWidth(t)) end
  local function bars(x, n, t, r, g, b) for i = 1, t do if i <= n then G.setColor(r, g, b) else G.setColor(.07, .2, .14) end; G.rectangle("fill", x+(i-1)*12*U, HUD_H*.25, 8*U, HUD_H*.5) end end
  local x = txt(T"score", 14*U, 90*U, VR, VG, VB) + 10*U; txt(tostring(game.score), x, LW, AR, AG, AB)
  x = txt(T"balls", LW*.38, 80*U, VR, VG, VB) + 10*U; bars(x, game.lives, 5, AR, AG, AB)
  local name = game.level..". "..game.opponentName()
  bars(LW-50*U, game.hitsLeft, 3, VR, VG, VB); local nw = min(F2:getWidth(name), LW*.27); txt(name, LW-60*U-nw, nw, VR, VG, VB)
  G.setColor(VR, VG, VB, .5); G.rectangle("fill", 0, HUD_H-2, LW, 2)
  G.setCanvas()
end
local function telemetryText()
  G.setFont(F3); G.setColor(VR, VG, VB)
  local x, h = LW-128*U, 17*U
  local y = LH - TELE_H + 9*U
  fit(T"speed", x, y, 66*U); fit(T"spin", x, y+h, 66*U); fit(T"distance", x, y+2*h, 66*U)
  G.setColor(AR, AG, AB)
  G.printf(tv, x, y, 114*U, "right"); G.printf(te, x, y+h, 114*U, "right"); G.printf(td, x, y+2*h, 114*U, "right")
end
local function summaryText()
  local t = T("points", {n=game.score})..", "..(summary.won and T"all_destroyed" or T("stopped_by", {name=game.opponentName()}))
  return summary.isBest and t..". "..T"new_best" or t
end
local function menu()
  G.setColor(2/255, 10/255, 6/255, .6); G.rectangle("fill", 0, 0, LW, LH)
  local L = menuRows()
  local hl, w = 33*U, 440*U
  local hint = paused and T"hint_pause" or summary and summaryText() or T"hint_start"
  local h = 118*U + #L*(hl + 4*U)
  local x, y = floor((LW-w)/2), floor((LH-h)/2)
  G.setColor(3/255, 19/255, 11/255, .95); G.rectangle("fill", x, y, w, h)
  G.setLineStyle("rough"); G.setLineWidth(2); G.setColor(VR, VG, VB); G.rectangle("line", x, y, w, h)
  G.setLineWidth(1); G.setColor(VR, VG, VB, .4); G.rectangle("line", x-6, y-6, w+12, h+12)
  G.setColor(VR, VG, VB); G.setFont(F1); fit(paused and T"title_pause" or summary and T(summary.won and "title_win" or "title_over") or "Plein effet", x+18*U, y+10*U, w-36*U)
  G.setFont(F3); fit(hint, x+18*U, y+52*U, w-36*U)
  local ly = y + 80*U
  for i, l in ipairs(L) do
    local on = i == row
    if on then G.setColor(AR, AG, AB); G.rectangle("fill", x+14*U, ly, w-28*U, hl); G.setColor(.1, .06, 0)
    else G.setColor(VR, VG, VB) end
    G.setFont(F2); local ty = ly + (hl - F2:getHeight())/2
    fit(l[1], x+26*U, ty, l[3] and 230*U or w-52*U)
    if l[3] then fit(on and "< "..l[3].." >" or l[3], x+w-176*U, ty, 150*U, "center") end
    ly = ly + hl + 4*U
  end
  G.setFont(F3); G.setColor(VR, VG, VB); fit(T"confirm", x+18*U, ly+6*U, 200*U)
  if settings.best > 0 then G.setColor(AR, AG, AB); fit(T("best", {n=settings.best}), x+w-218*U, ly+6*U, 200*U, "right") end
end


---------------------------------------------------------------- frame
function love.draw()
  drawHud()
  local crt = settings.crt == 1
  target, gain = batch, crt and .62 or 1
  batch:clear()
  planet()
  local b = game.b
  local z = clamp(b.z, 0, game.D)
  local x0, y0, k = P(-game.W, -game.H, z); local x1, y1 = P(game.W, game.H, z)
  ink(AR, AG, AB, .8); local w = max(1, 2.1*k)
  seg(x0,y0,x1,y0,w); seg(x1,y0,x1,y1,w); seg(x1,y1,x0,y1,w); seg(x0,y1,x0,y0,w)
  opponent(); ballGuides()
  if TELE_H > 0 then telemetry() end

  if crt then -- phosphor persistence: the previous frame fades by half
    G.setCanvas(scene); G.setBlendMode("alpha"); G.setColor(1, 1, 1, .5); G.draw(background)
    G.setBlendMode("add"); G.setColor(1, 1, 1); G.draw(batch)
    foreground()
    G.setColor(1, 1, 1); G.setCanvas(); G.setBlendMode("replace", "premultiplied")
    if crtShader then G.setShader(crtShader); G.draw(scene); G.setShader() else G.draw(scene) end
  else
    G.setBlendMode("replace", "premultiplied"); G.setColor(1, 1, 1); G.draw(background)
    G.setBlendMode("add"); G.draw(batch)
    foreground()
  end
  G.setBlendMode("alpha"); G.setColor(1, 1, 1)
  G.draw(hud, 0, 0)
  if TELE_H > 0 then telemetryText() end
  G.setFont(T1)
  for i = 1, #game.popups do
    local o = game.popups[i]
    local x, y = P(o.x, o.y, .4); local a, l = clamp(2-o.t*2, 0, 1), T1:getWidth(o.text)/2
    x, y = clamp(x, l+8*U, LW-l-8*U)-l, max(HUD_H, y - (30 + o.t*40)*U)
    G.setColor(0, 0, 0, a); G.print(o.text, x+2, y+2); G.setColor(AR, AG, AB, a); G.print(o.text, x, y)
  end
  local m = inMenu()
  if game.message ~= "" and not m then
    G.setColor(0, 0, 0); fit(game.message, 20*U+2, HUD_H+32*U+2, LW-40*U, "center")
    G.setColor(AR, AG, AB); fit(game.message, 20*U, HUD_H+32*U, LW-40*U, "center")
  end
  if m then menu() end
  if crt and (m or not crtShader) then G.setColor(1, 1, 1); G.draw(scanlines) end
end

-- Recomputes the layout for any screen size and shape.
function resize()
  LW, LH = G.getDimensions()
  U = min(LH/480, LW/640)
  lineScale = max(1, U)
  HUD_H, TELE_H = floor(34*U), settings.tele == 1 and floor(66*U) or 0
  local h = LH - HUD_H - TELE_H
  local a = clamp(LW/h, .7, 1.7)
  game.H = sqrt(1.5/a); game.W = game.H*a
  S = min(LW/2/game.W, h/2/game.H)*.98; CX, CY = LW/2, HUD_H + h/2
  if background then background:release(); scene:release(); scanlines:release(); hud:release() end
  background, scene, hud, hudKey = G.newCanvas(LW, LH), G.newCanvas(LW, LH), G.newCanvas(LW, HUD_H), nil
  -- Scanlines and vignette in a single image; the line pitch follows the resolution.
  local d = love.image.newImageData(LW, LH)
  local pitch = max(3, floor(3*U + .5))
  d:mapPixel(function(x, y)
    local u, v = (x/LW-.5)*2, (y/LH-.5)*2
    return 0, 0, 0, min(.8, (y%pitch >= pitch*2/3 and .3 or 0) + max(0, (u*u + v*v) - .9)*.5)
  end)
  scanlines = G.newImage(d); d:release()
  if crtShader then crtShader:send("scanlines", scanlines) end
  BW = (LW - 128*U - 14*U*4)/3; BY = LH - TELE_H + 25*U; BH = 34*U
  for i = 1, 3 do BX[i] = 14*U + (i-1)*(BW + 14*U) end
  buildScenery()
  if TELE_H > 0 then
    G.setCanvas(background); G.setFont(F3); G.setLineStyle("rough"); G.setLineWidth(1)
    G.setColor(2/255, 10/255, 6/255); G.rectangle("fill", 0, LH-TELE_H, LW, TELE_H)
    G.setColor(VR, VG, VB, .5); G.rectangle("fill", 0, LH-TELE_H, LW, 2)
    for i, t in ipairs{T"top_view", T"side_view", T"offset"} do
      G.setColor(VR, VG, VB); fit(t, BX[i], LH-TELE_H+3*U, BW)
      G.setColor(VR, VG, VB, .5); G.rectangle("line", BX[i], BY, BW, BH)
      G.setColor(VR, VG, VB, .18); G.line(BX[i], BY+BH/2, BX[i]+BW, BY+BH/2)
      for q = 1, 7 do G.line(BX[i]+BW*q/8, BY, BX[i]+BW*q/8, BY+BH) end
    end
    G.setCanvas()
  end
  G.setCanvas(scene); G.setBlendMode("replace", "premultiplied"); G.setColor(1,1,1); G.draw(background); G.setCanvas(); G.setBlendMode("alpha")
end
love.resize = resize

local function loadFonts()
  local extra = Lang.font()
  local function f(n, t)
    local size = floor(t*U + .5)
    local font = G.newFont(n, size)
    local others = {}
    if n ~= "text.ttf" then others[1] = G.newFont("text.ttf", size) end
    if extra then
      local ok, e = pcall(G.newFont, extra, size)
      if ok then others[#others+1] = e else print("cannot read the font of lang-"..Lang.code..".txt") end
    end
    if others[1] then font:setFallbacks(unpack(others)) end
    return font
  end
  F1, T1, F2, F3 = f("title.ttf", 26), f("text.ttf", 34), f("text.ttf", 25), f("text.ttf", 19)
end
function setLanguage(code)
  Lang.use(code)
  settings.lang = Lang.code
  loadFonts()
  if game.state == "serve" and game.message ~= "" then game.message = T"serve" end
  resize()
end

local coreUpdate = love.update
function love.update(dt)
  coreUpdate(dt)
  if paused then return end
  tt = tt + dt; no = no % 80 + 1; wave[no] = game.b.x - game.p.x
  if tt > .15 and TELE_H > 0 then -- six updates per second are enough to read
    tt = 0; local b = game.b
    tv = ("%.1f"):format(sqrt(b.vx^2 + b.vy^2 + b.vz^2)*10); te = ("%.1f"):format(sqrt(b.ax^2 + b.ay^2)*10); td = ("%.1f"):format(max(0, b.z)*10)
  end
end
function love.load()
  love.mouse.setVisible(false)
  if love.keyboard then love.keyboard.setKeyRepeat(false) end
  -- Line texture: bright core plus a soft glow, across the line.
  local d = love.image.newImageData(4, 16)
  d:mapPixel(function(_, y)
    local r = abs(y + .5 - 8)/8
    return 1, 1, 1, min(1, math.exp(-(r/.17)^2) + .26*math.exp(-(r/.5)^2)*(1-r))
  end)
  lineTex = G.newImage(d); lineTex:setFilter("linear", "linear")
  batch, bgBatch = G.newSpriteBatch(lineTex, 600, "stream"), G.newSpriteBatch(lineTex, 1200, "static")
  LW, LH = G.getDimensions(); U = min(LH/480, LW/640)
  local ok, sh = pcall(G.newShader, [[
    uniform Image scanlines;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(Texel(t, uv).rgb * (1.0 - Texel(scanlines, uv).a), 1.0); }
  ]])
  if ok then crtShader = sh end
  Lang.load()
  loadBall(); loadSettings(); loadSounds(); listPads()
  setLanguage(settings.lang)
  collectgarbage(); collectgarbage("setpause", 120)
end
