display.setStatusBar(display.HiddenStatusBar)
local physics = require("physics")
local json = require("json") 
physics.start()

-- Ajuste: caida mas natural
physics.setGravity(0, 50)
physics.setDrawMode("normal") 

local CX, CY = display.contentCenterX, display.contentCenterY
local W, H = display.contentWidth, display.contentHeight
math.randomseed(os.time())
local isSimulator = (system.getInfo("environment") == "simulator")

------------------------------------------------------------
-- PERSISTENCIA DE DATOS (High Score)
------------------------------------------------------------
local filePath = system.pathForFile("saveData.json", system.DocumentsDirectory)

local function loadHighScore()
    local file = io.open(filePath, "r")
    if file then
        local contents = file:read("*a")
        io.close(file)
        local data = json.decode(contents)
        return data.highScore or 0
    end
    return 0
end

local function saveHighScore(newScore)
    local file = io.open(filePath, "w")
    if file then
        local data = { highScore = newScore }
        file:write(json.encode(data))
        io.close(file)
    end
end

local highScore = loadHighScore()

------------------------------------------------------------
-- ESCALAS TABLETA
------------------------------------------------------------
local minSide = math.min(W, H)
local UI_MARGIN = math.floor(minSide * 0.03)
local BTN_SIZE = math.max(92, math.floor(minSide * 0.14))
local HUD_SIZE = math.max(22, math.floor(minSide * 0.05))
local PLAYER_W = math.max(44, math.floor(minSide * 0.06))
local PLAYER_H = math.max(58, math.floor(minSide * 0.08))
local COIN_R = math.max(12, math.floor(minSide * 0.018))
local STAR_R = math.max(14, math.floor(minSide * 0.022)) 
local ENEMY_W = math.max(44, math.floor(minSide * 0.065))
local ENEMY_H = math.max(30, math.floor(minSide * 0.045))
local PLATFORM_H = math.max(18, math.floor(minSide * 0.026))
local GROUND_Y = math.floor(H * 0.74)

------------------------------------------------------------
-- REGLAS Y VARIABLES DE ESTADO
------------------------------------------------------------
local TARGET_SCORE = 100
local INITIAL_TIME = 60 
local STAR_DURATION = 8 
local timeLeft = INITIAL_TIME
local score = 0
local lives = 3
local state = "playing" 
local COIN_SCORE = 1
local STOMP_SCORE = 2
local HIT_PENALTY = 5

------------------------------------------------------------
-- AUDIO
------------------------------------------------------------
audio.reserveChannels(3)
local sndJump = audio.loadSound("jump.mp3")
local sndCollect = audio.loadSound("collect.mp3")
local music = audio.loadStream("fondo.mp3")
audio.setVolume(0.35, { channel=1 })
audio.setVolume(0.85, { channel=2 })
audio.setVolume(0.75, { channel=3 })

pcall(function()
    audio.play(music, { channel=1, loops=-1 })
end)

------------------------------------------------------------
-- GRUPOS
------------------------------------------------------------
local gWorld = display.newGroup()
local gUI = display.newGroup()

local bg = display.newRect(gWorld, CX, CY, W, H)
bg:setFillColor(0.06, 0.08, 0.14)

------------------------------------------------------------
-- HUD
------------------------------------------------------------
local hud = display.newText({
    parent = gUI,
    text = "",
    x = UI_MARGIN, y = UI_MARGIN,
    font = native.systemFontBold,
    fontSize = HUD_SIZE
})
hud.anchorX, hud.anchorY = 0, 0

local highScoreHud = display.newText({
    parent = gUI,
    text = "Best: " .. highScore,
    x = W - UI_MARGIN, y = UI_MARGIN,
    font = native.systemFontBold,
    fontSize = HUD_SIZE
})
highScoreHud.anchorX, highScoreHud.anchorY = 1, 0

local function updateHUD()
    local starText = (player and player.isInvincible) and " | ⭐ INVENCIBLE!" or ""
    hud.text = string.format("Score: %d/%d | Lives: %d | Time: %d%s", score, TARGET_SCORE, lives, math.ceil(timeLeft), starText)
    
    if score > highScore then
        highScoreHud.text = "Best: " .. score
        highScoreHud:setFillColor(1, 0.85, 0.2) 
    else
        highScoreHud.text = "Best: " .. highScore
        highScoreHud:setFillColor(1, 1, 1)
    end

    if timeLeft < 10 then hud:setFillColor(1, 0.2, 0.2) else hud:setFillColor(1,1,1) end
end

local helpTxt = display.newText({
    parent = gUI,
    text = "Controles: ◀ ▶ Mover | ▲ Saltar",
    x = CX, y = H - UI_MARGIN*0.8,
    width = W * 0.96,
    font = native.systemFont,
    fontSize = math.max(18, math.floor(HUD_SIZE * 0.72)),
    align = "center"
})
helpTxt.anchorY = 1
helpTxt:setFillColor(1,1,1,0.85)

------------------------------------------------------------
-- MENSAJES FIN DE JUEGO
------------------------------------------------------------
local endTxt = display.newText({
    parent = gUI,
    text = "",
    x = CX, y = CY,
    width = W*0.85,
    font = native.systemFontBold,
    fontSize = math.max(42, math.floor(minSide*0.08)),
    align = "center"
})
endTxt.isVisible = false

------------------------------------------------------------
-- SISTEMA DE PAUSA (Nuevo)
------------------------------------------------------------
local btnPauseLabel -- Declaración anticipada

local function togglePause()
    if state == "playing" then
        state = "paused"
        physics.pause()
        btnPauseLabel.text = "REANUDAR"
        endTxt.text = "JUEGO PAUSADO"
        endTxt:setFillColor(217/255, 0/255, 65/255)
        endTxt.isVisible = true
    elseif state == "paused" then
        state = "playing"
        physics.start()
        btnPauseLabel.text = "PAUSA"
        endTxt.isVisible = false
        -- Importante: reseteamos el tiempo del loop para evitar saltos
        lastTime = system.getTimer() 
    end
end

local btnPause = display.newRoundedRect(gUI, W - UI_MARGIN - BTN_SIZE*0.75, UI_MARGIN + BTN_SIZE*0.5, BTN_SIZE * 1.2, BTN_SIZE * 0.5, 12)
btnPause:setFillColor(0, 0, 0, 0.4)
btnPause.strokeWidth = 2
btnPause:setStrokeColor(1, 1, 1, 0.3)

btnPauseLabel = display.newText({
    parent = gUI,
    text = "PAUSA",
    x = btnPause.x,
    y = btnPause.y,
    font = native.systemFontBold,
    fontSize = 18
})
btnPause:addEventListener("tap", togglePause)

------------------------------------------------------------
-- PROCESO DE FIN DE JUEGO
------------------------------------------------------------
local function checkHighScore()
    if score > highScore then
        highScore = score
        saveHighScore(highScore)
    end
end

local function win()
    state = "win"
    checkHighScore()
    endTxt.text = "¡MISION CUMPLIDA!\nToca REINICIAR"
    endTxt:setFillColor(0.7, 1, 0.85)
    endTxt.isVisible = true
end

local function lose(reason)
    state = "lose"
    checkHighScore()
    local msg = "GAME OVER"
    if reason == "time" then msg = "¡TIEMPO AGOTADO!" end
    endTxt.text = msg .. "\nToca REINICIAR"
    endTxt:setFillColor(1, 0.3, 0.3)
    endTxt.isVisible = true
end

------------------------------------------------------------
-- CAMARA E INPUT
------------------------------------------------------------
local cameraX = 0
local scrollSpeed = math.floor(W * 0.18)
local function setCamera(x)
    cameraX = x
    gWorld.x = -cameraX
end

local move = { left=false, right=false }

local function makeBtn(label, x, y)
    local g = display.newGroup()
    gUI:insert(g)
    local btn = display.newRoundedRect(g, x, y, BTN_SIZE, BTN_SIZE, math.floor(BTN_SIZE*0.22))
    btn:setFillColor(0,0,0,0.28)
    btn.strokeWidth = 3
    btn:setStrokeColor(1,1,1,0.35)
    local t = display.newText({ parent=g, text=label, x=x, y=y, font=native.systemFontBold, fontSize=math.floor(BTN_SIZE*0.48)})
    return btn
end

local baseY = H - UI_MARGIN - BTN_SIZE*0.72 - (helpTxt.height * 0.15)
local btnLeft = makeBtn("◀", UI_MARGIN + BTN_SIZE*0.75, baseY)
local btnRight = makeBtn("▶", UI_MARGIN + BTN_SIZE*1.95, baseY)
local btnJump = makeBtn("▲", W - UI_MARGIN - BTN_SIZE*0.75, baseY)

local function bindHold(btn, key)
    btn:addEventListener("touch", function(e)
        if state ~= "playing" then return true end
        if e.phase == "began" then
            display.getCurrentStage():setFocus(e.target)
            move[key] = true
        elseif e.phase == "ended" or e.phase == "cancelled" then
            display.getCurrentStage():setFocus(nil)
            move[key] = false
        end
        return true
    end)
end
bindHold(btnLeft, "left")
bindHold(btnRight, "right")

------------------------------------------------------------
-- PLAYER Y OBJETOS
------------------------------------------------------------
local player = display.newRoundedRect(gWorld, 160, GROUND_Y - PLAYER_H, PLAYER_W, PLAYER_H, math.floor(PLAYER_W*0.25))
player:setFillColor(0.95, 0.62, 0.18)
physics.addBody(player, "dynamic", { density=1.0, friction=0.0, bounce=0.0 })
player.isFixedRotation = true
player.isPlayer = true
player.onGround = false
player.jumpsLeft = 2
player.invul = 0
player.isInvincible = false
player.starTimer = 0

local MOVE_SPEED = math.floor(W * 0.22)
local JUMP_VY = -math.floor(H * 0.95)

local platforms, coins, enemies, stars = {}, {}, {}, {}
local nextChunkX = 0
local CHUNK_W = math.floor(W * 0.42)

local function removeObj(obj) if obj and obj.removeSelf then obj:removeSelf() end end

local function addPlatform(x, y, w, h)
    local r = display.newRect(gWorld, x + w*0.5, y + h*0.5, w, h)
    r:setFillColor(0.22, 0.24, 0.34)
    physics.addBody(r, "static", { friction=0.95, bounce=0.0 })
    r.isPlatform = true
    platforms[#platforms+1] = r
end

local function addCoin(x, y)
    local c = display.newCircle(gWorld, x, y, COIN_R)
    c:setFillColor(1, 0.85, 0.25)
    physics.addBody(c, "static", { isSensor=true, radius=COIN_R })
    c.isCoin = true
    coins[#coins+1] = c
end

local function addStar(x, y)
    local s = display.newCircle(gWorld, x, y, STAR_R)
    s:setFillColor(0.4, 1, 1) 
    s.strokeWidth = 3
    s:setStrokeColor(1, 1, 1)
    physics.addBody(s, "static", { isSensor=true, radius=STAR_R })
    s.isStar = true
    stars[#stars+1] = s
end

local function addEnemy(xMin, xMax, y)
    local e = display.newRoundedRect(gWorld, xMin, y - ENEMY_H*0.5, ENEMY_W, ENEMY_H, math.floor(ENEMY_H*0.3))
    e:setFillColor(1,1,1)
    physics.addBody(e, "kinematic", { bounce=0.0, friction=0.0 })
    e.isEnemy = true
    e.xMin, e.xMax, e.dir = xMin, xMax, 1
    e.speed = math.random(math.floor(W*0.07), math.floor(W*0.11))
    enemies[#enemies+1] = e
end

local function buildChunk(startX)
    local last = startX
    for _=1, math.random(1,2) do
        local gapW, segW = math.random(W*0.07, W*0.12), math.random(W*0.12, W*0.22)
        addPlatform(last, GROUND_Y, segW, H - GROUND_Y)
        last = last + segW + gapW
    end
    if last < startX + CHUNK_W then addPlatform(last, GROUND_Y, (startX+CHUNK_W) - last, H - GROUND_Y) end
    
    for _=1, math.random(1,3) do
        local pw, px, py = math.random(W*0.1, W*0.18), math.random(startX+50, startX+CHUNK_W-150), math.random(H*0.44, H*0.64)
        addPlatform(px, py, pw, PLATFORM_H)
        addCoin(px + pw/2, py - 40)
        
        if math.random() < 0.5 then addEnemy(px+20, px+pw-20, py) end
        if math.random() < 0.15 then addStar(px + pw/2, py - 110) end
    end
end

------------------------------------------------------------
-- REINICIO Y COLISIONES
------------------------------------------------------------
local function restart()
    physics.start() -- Asegurar que la física esté activa
    for i=#platforms,1,-1 do removeObj(platforms[i]) end
    for i=#coins,1,-1 do removeObj(coins[i]) end
    for i=#enemies,1,-1 do removeObj(enemies[i]) end
    for i=#stars,1,-1 do removeObj(stars[i]) end
    platforms, coins, enemies, stars = {}, {}, {}, {}
    score, lives, timeLeft = 0, 3, INITIAL_TIME
    player.isInvincible = false
    player.starTimer = 0
    player:setFillColor(0.95, 0.62, 0.18)
    state = "playing"
    endTxt.isVisible = false
    btnPauseLabel.text = "PAUSA"
    player.x, player.y = 160, GROUND_Y - PLAYER_H
    player:setLinearVelocity(0, 0)
    setCamera(0)
    nextChunkX = 0
    for i=1,3 do buildChunk(nextChunkX); nextChunkX = nextChunkX + CHUNK_W end
    updateHUD()
end

local function onCollision(e)
    if state ~= "playing" then return end
    local p = (e.object1.isPlayer and e.object1) or (e.object2.isPlayer and e.object2)
    local o = (p == e.object1) and e.object2 or e.object1
    if not p then return end

    if e.phase == "began" then
        if o.isPlatform then 
            p.onGround, p.jumpsLeft = true, 2
        elseif o.isCoin then 
            removeObj(o); score = score + COIN_SCORE; updateHUD()
            if score >= TARGET_SCORE then win() end
        elseif o.isStar then
            removeObj(o)
            p.isInvincible = true
            p.starTimer = STAR_DURATION
        elseif o.isEnemy then
            local vx, vy = p:getLinearVelocity()
            if p.isInvincible or vy > 10 then 
                removeObj(o); 
                if not p.isInvincible then p:setLinearVelocity(vx, JUMP_VY*0.7) end
                score = score + STOMP_SCORE
                updateHUD()
            elseif p.invul <= 0 then
                lives = lives - 1; p.invul = 1.2; score = math.max(0, score - HIT_PENALTY)
                updateHUD()
                if lives <= 0 then lose("death") end
            end
        end
    end
end
Runtime:addEventListener("collision", onCollision)

btnJump:addEventListener("tap", function()
    if state == "playing" and (player.onGround or player.jumpsLeft > 0) then
        player:setLinearVelocity(0, JUMP_VY)
        player.jumpsLeft = player.jumpsLeft - 1
        player.onGround = false
    end
    return true
end)

------------------------------------------------------------
-- LOOP PRINCIPAL
------------------------------------------------------------
local lastTime = system.getTimer()

Runtime:addEventListener("enterFrame", function()
    local now = system.getTimer()
    local dt = (now - lastTime) / 1000
    lastTime = now

    if state ~= "playing" then return end

    timeLeft = timeLeft - dt
    if timeLeft <= 0 then
        timeLeft = 0; updateHUD(); lose("time"); return
    end

    if player.isInvincible then
        player.starTimer = player.starTimer - dt
        player:setFillColor(math.random(), math.random(), math.random())
        if player.starTimer <= 0 then
            player.isInvincible = false
            player:setFillColor(0.95, 0.62, 0.18)
        end
    end
    updateHUD()

    setCamera(cameraX + scrollSpeed * dt)
    local vx, vy = player:getLinearVelocity()
    local dx = 0
    if move.left then dx = -MOVE_SPEED end
    if move.right then dx = MOVE_SPEED end
    player:setLinearVelocity(dx, vy)

    if player.x < cameraX + 50 then player.x = cameraX + 50 end
    
    if player.invul > 0 and not player.isInvincible then 
        player.invul = player.invul - dt 
        player.alpha = (math.floor(player.invul*10)%2==0) and 0.5 or 1
    elseif not player.isInvincible then 
        player.alpha = 1 
    end

    for i=1,#enemies do
        local e = enemies[i]
        if e.x then
            e.x = e.x + (e.dir * e.speed * dt)
            if e.x < e.xMin or e.x > e.xMax then e.dir = e.dir * -1 end
        end
    end

    if player.y > H + 100 then 
        lives = lives - 1; updateHUD()
        player.x, player.y = cameraX + 160, GROUND_Y - 200
        player.isInvincible = false 
        if lives <= 0 then lose("death") end
    end

    if (nextChunkX - cameraX) < W * 1.5 then
        buildChunk(nextChunkX)
        nextChunkX = nextChunkX + CHUNK_W
    end
end)

local btnR = display.newRoundedRect(gUI, CX, H - UI_MARGIN - BTN_SIZE*0.25, BTN_SIZE*2.1, BTN_SIZE*0.7, 18)
btnR:setFillColor(0,0,0,0.5)
display.newText({parent=gUI, text="REINICIAR", x=CX, y=btnR.y, font=native.systemFontBold, fontSize=20})
btnR:addEventListener("tap", restart)

-- Iniciar primer escenario
for i=1,3 do buildChunk(nextChunkX); nextChunkX = nextChunkX + CHUNK_W end
updateHUD()