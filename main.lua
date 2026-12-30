local BOARD_W = 10
local BOARD_H = 20
local CELL = 26
local BOARD_X = 270
local BOARD_Y = 50
local MENU_COLS = 33
local MENU_ROWS = 25
local MENU_CELL = 24
local MENU_X = 4

local NAMES = {"I", "J", "L", "O", "S", "T", "Z"}
local WHITE = {0.9, 0.93, 1.0}
local ACCENT = {0.25, 0.85, 1.0}
local MUTED = {0.55, 0.6, 0.7}
local RED = {1.0, 0.35, 0.4}

local COLORS = {
  I = {0.1, 0.85, 0.95},
  J = {0.25, 0.45, 0.95},
  L = {0.95, 0.6, 0.2},
  O = {0.95, 0.85, 0.25},
  S = {0.25, 0.85, 0.45},
  T = {0.65, 0.35, 0.9},
  Z = {0.95, 0.3, 0.35}
}

local SHAPES = {
  I = {
    {0, 0, 0, 0},
    {1, 1, 1, 1},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  },
  J = {
    {1, 0, 0, 0},
    {1, 1, 1, 0},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  },
  L = {
    {0, 0, 1, 0},
    {1, 1, 1, 0},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  },
  O = {
    {0, 1, 1, 0},
    {0, 1, 1, 0},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  },
  S = {
    {0, 1, 1, 0},
    {1, 1, 0, 0},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  },
  T = {
    {0, 1, 0, 0},
    {1, 1, 1, 0},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  },
  Z = {
    {1, 1, 0, 0},
    {0, 1, 1, 0},
    {0, 0, 0, 0},
    {0, 0, 0, 0}
  }
}

local board
local current
local nextQueue = {}
local bag = {}
local holdName
local canHold = true
local score = 0
local highScore = 0
local level = 1
local lines = 0
local combo = -1
local newHighScore = false
local state = "menu"
local menuIndex = 1
local pauseIndex = 1
local gameoverIndex = 1
local soundOn = true
local sounds = {}
local music
local dropTimer = 0
local softTimer = 0
local horizontalDir = 0
local dasTimer = 0
local arrTimer = 0
local keysDown = {}
local particles = {}
local shake = 0
local elapsed = 0
local menuBoard
local menuCurrent
local menuDropTimer = 0
local titleFont
local bigFont
local font
local smallFont

local function copyMatrix(matrix)
  local result = {}
  for r = 1, #matrix do
    result[r] = {}
    for c = 1, #matrix[r] do
      result[r][c] = matrix[r][c]
    end
  end
  return result
end

local function emptyRow()
  local row = {}
  for x = 1, BOARD_W do
    row[x] = 0
  end
  return row
end

local function emptyBoard()
  local result = {}
  for y = 1, BOARD_H do
    result[y] = emptyRow()
  end
  return result
end

local function refillBag()
  bag = {}
  for _, name in ipairs(NAMES) do
    bag[#bag + 1] = name
  end
  for i = #bag, 2, -1 do
    local j = math.random(i)
    bag[i], bag[j] = bag[j], bag[i]
  end
end

local function drawFromBag()
  if #bag == 0 then
    refillBag()
  end
  return table.remove(bag)
end

local function fillNextQueue()
  while #nextQueue < 4 do
    nextQueue[#nextQueue + 1] = drawFromBag()
  end
end

local function makePiece(name)
  return {
    name = name,
    matrix = copyMatrix(SHAPES[name]),
    x = 3,
    y = 1
  }
end

local function collides(matrix, px, py)
  for r = 1, #matrix do
    for c = 1, #matrix[r] do
      if matrix[r][c] == 1 then
        local x = px + c - 1
        local y = py + r - 1
        if x < 1 or x > BOARD_W or y > BOARD_H then
          return true
        end
        if y >= 1 and board[y][x] ~= 0 then
          return true
        end
      end
    end
  end
  return false
end

local function playSound(name)
  if soundOn and sounds[name] then
    sounds[name]:stop()
    sounds[name]:play()
  end
end

local function playMusic()
  if soundOn and music and not music:isPlaying() then
    music:play()
  end
end

local function saveHighScore()
  love.filesystem.write("highscore.txt", tostring(highScore))
end

local function addParticles(px, py, color, count)
  for i = 1, count do
    local life = math.random(30, 70) / 100
    particles[#particles + 1] = {
      x = px,
      y = py,
      vx = math.random(-120, 120),
      vy = math.random(-180, -40),
      life = life,
      maxLife = life,
      color = color,
      size = math.random(2, 5)
    }
  end
end

local function updateParticles(dt)
  for i = #particles, 1, -1 do
    local p = particles[i]
    p.life = p.life - dt
    if p.life <= 0 then
      table.remove(particles, i)
    else
      p.x = p.x + p.vx * dt
      p.y = p.y + p.vy * dt
      p.vy = p.vy + 300 * dt
    end
  end
end

local function triggerGameOver()
  newHighScore = false
  if score > highScore then
    highScore = score
    newHighScore = true
    saveHighScore()
  end
  state = "gameover"
  gameoverIndex = 1
  horizontalDir = 0
  playSound("gameover")
  if music then
    music:stop()
  end
end

local function gravityInterval()
  return math.max(0.06, 0.8 - (level - 1) * 0.07)
end

local function clearLines()
  local cleared = 0
  local y = BOARD_H
  while y >= 1 do
    local full = true
    for x = 1, BOARD_W do
      if board[y][x] == 0 then
        full = false
        break
      end
    end
    if full then
      local rowColor = COLORS[board[y][1]] or COLORS.I
      addParticles(BOARD_X + BOARD_W * CELL / 2, BOARD_Y + (y - 0.5) * CELL, rowColor, 24)
      table.remove(board, y)
      table.insert(board, 1, emptyRow())
      cleared = cleared + 1
      y = BOARD_H
    else
      y = y - 1
    end
  end
  if cleared > 0 then
    local base = {100, 300, 500, 800}
    combo = combo + 1
    local gained = base[cleared] * level
    if combo > 0 then
      gained = gained + 50 * combo * level
    end
    score = score + gained
    lines = lines + cleared
    if cleared == 4 then
      shake = 10
      playSound("tetris")
    else
      playSound("clear")
    end
    local newLevel = math.floor(lines / 10) + 1
    if newLevel > level then
      level = newLevel
      playSound("level")
    end
  else
    combo = -1
  end
end

local function spawnNext()
  if #nextQueue == 0 then
    fillNextQueue()
  end
  current = makePiece(table.remove(nextQueue, 1))
  fillNextQueue()
  dropTimer = 0
  softTimer = 0
  canHold = true
  if collides(current.matrix, current.x, current.y) then
    triggerGameOver()
  end
end

local function lockPiece()
  for r = 1, 4 do
    for c = 1, 4 do
      if current.matrix[r][c] == 1 then
        local x = current.x + c - 1
        local y = current.y + r - 1
        if y < 1 or y > BOARD_H or x < 1 or x > BOARD_W then
          triggerGameOver()
          return
        end
        board[y][x] = current.name
        addParticles(BOARD_X + (x - 1) * CELL + CELL / 2, BOARD_Y + (y - 1) * CELL + CELL / 2, COLORS[current.name], 1)
      end
    end
  end
  playSound("lock")
  clearLines()
  spawnNext()
end

local function startGame()
  board = emptyBoard()
  bag = {}
  nextQueue = {}
  fillNextQueue()
  holdName = nil
  score = 0
  level = 1
  lines = 0
  combo = -1
  newHighScore = false
  particles = {}
  shake = 0
  dropTimer = 0
  softTimer = 0
  horizontalDir = 0
  dasTimer = 0
  arrTimer = 0
  keysDown = {}
  state = "playing"
  spawnNext()
  playMusic()
end

local function moveHorizontal(dir, silent)
  local nx = current.x + dir
  if not collides(current.matrix, nx, current.y) then
    current.x = nx
    if not silent then
      playSound("move")
    end
  end
end

local function rotateMatrix(matrix, dir)
  local n = #matrix
  local result = {}
  for r = 1, n do
    result[r] = {}
    for c = 1, n do
      if dir == "cw" then
        result[r][c] = matrix[n - c + 1][r]
      else
        result[r][c] = matrix[c][n - r + 1]
      end
    end
  end
  return result
end

local function rotatePiece(dir)
  if current.name == "O" then
    return
  end
  local rotated = rotateMatrix(current.matrix, dir)
  local kicks = {
    {0, 0},
    {-1, 0},
    {1, 0},
    {0, -1},
    {-2, 0},
    {2, 0},
    {0, 1}
  }
  for _, kick in ipairs(kicks) do
    local nx = current.x + kick[1]
    local ny = current.y + kick[2]
    if not collides(rotated, nx, ny) then
      current.matrix = rotated
      current.x = nx
      current.y = ny
      playSound("rotate")
      return
    end
  end
end

local function softDropStep()
  if not collides(current.matrix, current.x, current.y + 1) then
    current.y = current.y + 1
    score = score + 1
  else
    lockPiece()
  end
end

local function hardDrop()
  local ghostY = current.y
  while not collides(current.matrix, current.x, ghostY + 1) do
    ghostY = ghostY + 1
  end
  score = score + (ghostY - current.y) * 2
  current.y = ghostY
  playSound("drop")
  lockPiece()
end

local function holdPiece()
  if not canHold then
    return
  end
  playSound("select")
  if holdName == nil then
    holdName = current.name
    spawnNext()
  else
    local previous = current.name
    current = makePiece(holdName)
    holdName = previous
    dropTimer = 0
    softTimer = 0
    if collides(current.matrix, current.x, current.y) then
      triggerGameOver()
    end
  end
  canHold = false
end

local function updatePlaying(dt)
  if horizontalDir ~= 0 then
    dasTimer = dasTimer - dt
    if dasTimer <= 0 then
      arrTimer = arrTimer + dt
      while arrTimer >= 0.045 do
        arrTimer = arrTimer - 0.045
        moveHorizontal(horizontalDir, true)
      end
    end
  end
  if state ~= "playing" then
    return
  end
  if keysDown["down"] then
    softTimer = softTimer + dt
    while softTimer >= 0.04 and state == "playing" do
      softTimer = softTimer - 0.04
      softDropStep()
    end
  else
    dropTimer = dropTimer + dt
    if dropTimer >= gravityInterval() then
      dropTimer = 0
      if not collides(current.matrix, current.x, current.y + 1) then
        current.y = current.y + 1
      else
        lockPiece()
      end
    end
  end
end

local function drawText(value, x, y, w, align, fontObject, color)
  love.graphics.setFont(fontObject or font)
  local c = color or WHITE
  love.graphics.setColor(c[1], c[2], c[3], c[4] or 1)
  love.graphics.printf(value, x, y, w, align or "left")
end

local function drawCell(px, py, size, color, alpha)
  local a = alpha or 1
  love.graphics.setColor(color[1], color[2], color[3], a)
  love.graphics.rectangle("fill", px + 1, py + 1, size - 2, size - 2, 4, 4)
  love.graphics.setColor(1, 1, 1, 0.18 * a)
  love.graphics.rectangle("fill", px + 3, py + 3, size - 6, 3, 2, 2)
end

local function drawBoardPiece(matrix, boardX, boardY, color, alpha, ghost)
  for r = 1, #matrix do
    for c = 1, #matrix[r] do
      if matrix[r][c] == 1 then
        local bx = boardX + c - 1
        local by = boardY + r - 1
        if bx >= 1 and bx <= BOARD_W and by >= 1 and by <= BOARD_H then
          local px = BOARD_X + (bx - 1) * CELL
          local py = BOARD_Y + (by - 1) * CELL
          if ghost then
            love.graphics.setColor(color[1], color[2], color[3], 0.16 * alpha)
            love.graphics.rectangle("fill", px + 1, py + 1, CELL - 2, CELL - 2, 3, 3)
            love.graphics.setColor(color[1], color[2], color[3], 0.55 * alpha)
            love.graphics.rectangle("line", px + 2, py + 2, CELL - 4, CELL - 4, 3, 3)
          else
            drawCell(px, py, CELL, color, alpha)
          end
        end
      end
    end
  end
end

local function drawMiniPiece(name, cx, cy, size, alpha)
  local matrix = SHAPES[name]
  local minR, minC, maxR, maxC = 4, 4, 1, 1
  for r = 1, #matrix do
    for c = 1, #matrix[r] do
      if matrix[r][c] == 1 then
        minR = math.min(minR, r)
        minC = math.min(minC, c)
        maxR = math.max(maxR, r)
        maxC = math.max(maxC, c)
      end
    end
  end
  local w = (maxC - minC + 1) * size
  local h = (maxR - minR + 1) * size
  local ox = cx - w / 2
  local oy = cy - h / 2
  for r = 1, #matrix do
    for c = 1, #matrix[r] do
      if matrix[r][c] == 1 then
        local px = ox + (c - minC) * size
        local py = oy + (r - minR) * size
        drawCell(px, py, size, COLORS[name], alpha)
      end
    end
  end
end

local function drawPanel(x, y, w, h)
  love.graphics.setColor(0.08, 0.1, 0.15, 0.95)
  love.graphics.rectangle("fill", x, y, w, h, 8, 8)
  love.graphics.setColor(0.2, 0.25, 0.35, 0.8)
  love.graphics.rectangle("line", x, y, w, h, 8, 8)
end

local function drawOptions(options, index, y)
  for i, option in ipairs(options) do
    local oy = y + (i - 1) * 56
    if i == index then
      love.graphics.setColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.15)
      love.graphics.rectangle("fill", 250, oy - 8, 300, 42, 8, 8)
      love.graphics.setColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
      love.graphics.rectangle("line", 250, oy - 8, 300, 42, 8, 8)
    end
    drawText(option, 200, oy, 400, "center", font, i == index and ACCENT or WHITE)
  end
end

local function drawBoard()
  love.graphics.setColor(0.06, 0.07, 0.11, 1)
  love.graphics.rectangle("fill", BOARD_X - 6, BOARD_Y - 6, BOARD_W * CELL + 12, BOARD_H * CELL + 12, 8, 8)
  for y = 1, BOARD_H do
    for x = 1, BOARD_W do
      if board[y][x] ~= 0 then
        drawCell(BOARD_X + (x - 1) * CELL, BOARD_Y + (y - 1) * CELL, CELL, COLORS[board[y][x]], 1)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 0.06)
  for x = 0, BOARD_W do
    love.graphics.line(BOARD_X + x * CELL, BOARD_Y, BOARD_X + x * CELL, BOARD_Y + BOARD_H * CELL)
  end
  for y = 0, BOARD_H do
    love.graphics.line(BOARD_X, BOARD_Y + y * CELL, BOARD_X + BOARD_W * CELL, BOARD_Y + y * CELL)
  end
  if current then
    local ghostY = current.y
    while not collides(current.matrix, current.x, ghostY + 1) do
      ghostY = ghostY + 1
    end
    drawBoardPiece(current.matrix, current.x, ghostY, COLORS[current.name], 1, true)
    drawBoardPiece(current.matrix, current.x, current.y, COLORS[current.name], 1, false)
  end
  love.graphics.setColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.5)
  love.graphics.rectangle("line", BOARD_X - 6, BOARD_Y - 6, BOARD_W * CELL + 12, BOARD_H * CELL + 12, 8, 8)
end

local function drawHUD()
  drawPanel(40, 60, 190, 110)
  drawText("HOLD", 50, 72, 170, "left", smallFont, MUTED)
  if holdName then
    drawMiniPiece(holdName, 135, 130, 16, 0.9)
  else
    drawText("Empty", 50, 120, 170, "center", font, MUTED)
  end

  drawPanel(40, 185, 190, 240)
  drawText("NEXT", 50, 197, 170, "left", smallFont, MUTED)
  for i = 1, 3 do
    if nextQueue[i] then
      drawMiniPiece(nextQueue[i], 135, 250 + (i - 1) * 65, 14, 1)
    end
  end

  drawPanel(570, 60, 190, 220)
  drawText("SCORE", 585, 75, 160, "left", smallFont, MUTED)
  drawText(tostring(score), 585, 98, 160, "left", font, WHITE)
  drawText("HIGH SCORE", 585, 135, 160, "left", smallFont, MUTED)
  drawText(tostring(highScore), 585, 158, 160, "left", font, WHITE)
  drawText("LEVEL  " .. tostring(level), 585, 195, 160, "left", font, ACCENT)
  drawText("LINES  " .. tostring(lines), 585, 225, 160, "left", font, WHITE)
  if combo > 0 then
    drawText("COMBO x" .. tostring(combo), 585, 255, 160, "left", smallFont, ACCENT)
  end

  drawPanel(570, 300, 190, 250)
  drawText("CONTROLS", 585, 312, 160, "left", smallFont, MUTED)
  local controls = {
    "Left / Right  Move",
    "Down  Soft drop",
    "Up / X  Rotate CW",
    "Z  Rotate CCW",
    "Space  Hard drop",
    "C / Shift  Hold",
    "P / Esc  Pause"
  }
  for i, control in ipairs(controls) do
    drawText(control, 585, 340 + (i - 1) * 27, 170, "left", smallFont, WHITE)
  end
end

local function drawGame()
  love.graphics.push()
  if shake > 0 then
    love.graphics.translate(math.sin(elapsed * 80) * shake, math.cos(elapsed * 90) * shake)
  end
  drawText("TETRIS", BOARD_X, 14, BOARD_W * CELL, "center", smallFont, ACCENT)
  drawBoard()
  for _, p in ipairs(particles) do
    love.graphics.setColor(p.color[1], p.color[2], p.color[3], p.life / p.maxLife)
    love.graphics.rectangle("fill", p.x, p.y, p.size, p.size)
  end
  drawHUD()
  love.graphics.pop()
end

local function menuEmptyRow()
  local row = {}
  for x = 1, MENU_COLS do
    row[x] = 0
  end
  return row
end

local function menuEmptyBoard()
  local result = {}
  for y = 1, MENU_ROWS do
    result[y] = menuEmptyRow()
  end
  return result
end

local function menuCollides(matrix, px, py)
  for r = 1, #matrix do
    for c = 1, #matrix[r] do
      if matrix[r][c] == 1 then
        local x = px + c - 1
        local y = py + r - 1
        if x < 1 or x > MENU_COLS or y > MENU_ROWS then
          return true
        end
        if y >= 1 and menuBoard[y][x] ~= 0 then
          return true
        end
      end
    end
  end
  return false
end

local function menuClearLines()
  local y = MENU_ROWS
  while y >= 1 do
    local full = true
    for x = 1, MENU_COLS do
      if menuBoard[y][x] == 0 then
        full = false
        break
      end
    end
    if full then
      table.remove(menuBoard, y)
      table.insert(menuBoard, 1, menuEmptyRow())
      y = MENU_ROWS
    else
      y = y - 1
    end
  end
end

local function menuSpawn()
  local name = NAMES[math.random(#NAMES)]
  menuCurrent = {
    name = name,
    matrix = copyMatrix(SHAPES[name]),
    x = math.floor((MENU_COLS - 4) / 2) + 1,
    y = 0
  }
  if menuCollides(menuCurrent.matrix, menuCurrent.x, menuCurrent.y) then
    menuBoard = menuEmptyBoard()
  end
  menuDropTimer = 0
end

local function menuReset()
  menuBoard = menuEmptyBoard()
  menuDropTimer = 0
  menuSpawn()
end

local function menuLock()
  local lockOut = false
  for r = 1, 4 do
    for c = 1, 4 do
      if menuCurrent.matrix[r][c] == 1 then
        local x = menuCurrent.x + c - 1
        local y = menuCurrent.y + r - 1
        if y < 1 then
          lockOut = true
        elseif y <= MENU_ROWS and x >= 1 and x <= MENU_COLS then
          menuBoard[y][x] = menuCurrent.name
        end
      end
    end
  end
  if lockOut then
    menuReset()
    return
  end
  menuClearLines()
  menuSpawn()
end

local function menuUpdate(dt)
  if not menuBoard or not menuCurrent then
    menuReset()
    return
  end
  menuDropTimer = menuDropTimer + dt
  if menuDropTimer >= 0.3 then
    menuDropTimer = 0
    if not menuCollides(menuCurrent.matrix, menuCurrent.x, menuCurrent.y + 1) then
      menuCurrent.y = menuCurrent.y + 1
    else
      menuLock()
    end
  end
end

local function menuDrawCell(x, y, name, alpha)
  local color = COLORS[name]
  love.graphics.setColor(color[1], color[2], color[3], alpha)
  love.graphics.rectangle("fill", MENU_X + (x - 1) * MENU_CELL + 1, (y - 1) * MENU_CELL + 1, MENU_CELL - 2, MENU_CELL - 2, 3, 3)
end

local function menuDraw()
  for y = 1, MENU_ROWS do
    for x = 1, MENU_COLS do
      if menuBoard[y][x] ~= 0 then
        menuDrawCell(x, y, menuBoard[y][x], 0.08)
      end
    end
  end
  if menuCurrent then
    for r = 1, 4 do
      for c = 1, 4 do
        if menuCurrent.matrix[r][c] == 1 then
          local x = menuCurrent.x + c - 1
          local y = menuCurrent.y + r - 1
          if x >= 1 and x <= MENU_COLS and y >= 1 and y <= MENU_ROWS then
            menuDrawCell(x, y, menuCurrent.name, 0.16)
          end
        end
      end
    end
  end
end

local function drawMenu()
  menuDraw()
  drawText("TETRIS", 100, 95, 600, "center", titleFont, ACCENT)
  drawText("LOVE2D EDITION", 100, 165, 600, "center", font, MUTED)
  local items = {
    "Start Game",
    "How to Play",
    "Sound: " .. (soundOn and "On" or "Off"),
    "Quit"
  }
  drawOptions(items, menuIndex, 250)
  drawText("Up / Down to select    Enter to confirm", 100, 540, 600, "center", smallFont, MUTED)
end

local function drawHowTo()
  drawText("HOW TO PLAY", 50, 45, 700, "center", bigFont, ACCENT)
  local entries = {
    "Complete horizontal rows to clear them and score points.",
    "Left / Right: Move     Down: Soft drop     Space: Hard drop",
    "Up / X: Rotate clockwise     Z: Rotate counterclockwise",
    "C / Shift: Hold piece     P / Esc: Pause",
    "Clear 4 lines at once for a Tetris and a large bonus.",
    "Every 10 lines increases your level and fall speed.",
    "Press Enter or Esc to go back."
  }
  for i, entry in ipairs(entries) do
    drawText(entry, 50, 135 + (i - 1) * 55, 700, "center", font, i == 7 and MUTED or WHITE)
  end
end

local function drawPaused()
  love.graphics.setColor(0, 0, 0, 0.65)
  love.graphics.rectangle("fill", 0, 0, 800, 600)
  drawText("PAUSED", 100, 130, 600, "center", bigFont, ACCENT)
  drawOptions({"Resume", "Restart", "Quit to Menu"}, pauseIndex, 260)
  drawText("P / Esc to resume", 100, 500, 600, "center", smallFont, MUTED)
end

local function drawGameOver()
  love.graphics.setColor(0, 0, 0, 0.7)
  love.graphics.rectangle("fill", 0, 0, 800, 600)
  drawText("GAME OVER", 100, 90, 600, "center", bigFont, RED)
  drawText("Score: " .. tostring(score), 100, 165, 600, "center", font, WHITE)
  drawText("High Score: " .. tostring(highScore), 100, 205, 600, "center", font, WHITE)
  if newHighScore then
    drawText("New High Score!", 100, 245, 600, "center", font, ACCENT)
  end
  drawOptions({"Play Again", "Main Menu"}, gameoverIndex, 340)
  drawText("R to play again    Esc for main menu", 100, 510, 600, "center", smallFont, MUTED)
end

local function toggleSound()
  soundOn = not soundOn
  if soundOn then
    playMusic()
  else
    love.audio.stop()
  end
end

local function activateMenu()
  if menuIndex == 1 then
    startGame()
  elseif menuIndex == 2 then
    state = "howto"
  elseif menuIndex == 3 then
    toggleSound()
  elseif menuIndex == 4 then
    love.event.quit()
  end
end

function love.load()
  math.randomseed(os.time())
  titleFont = love.graphics.newFont(54)
  bigFont = love.graphics.newFont(32)
  font = love.graphics.newFont(20)
  smallFont = love.graphics.newFont(14)
  menuReset()
  local soundNames = {"move", "rotate", "lock", "clear", "tetris", "level", "select", "drop", "gameover"}
  for _, name in ipairs(soundNames) do
    sounds[name] = love.audio.newSource("assets/sounds/" .. name .. ".wav", "static")
  end
  music = love.audio.newSource("assets/sounds/music.wav", "stream")
  music:setLooping(true)
  music:setVolume(0.22)
  local stored = love.filesystem.read("highscore.txt")
  if stored then
    highScore = tonumber(stored) or 0
  end
  playMusic()
end

function love.update(dt)
  elapsed = elapsed + dt
  updateParticles(dt)
  shake = math.max(0, shake - dt * 30)
  if state == "menu" then
    menuUpdate(dt)
  elseif state == "playing" then
    updatePlaying(dt)
  end
end

function love.draw()
  love.graphics.setBackgroundColor(0.04, 0.05, 0.08)
  if state == "menu" then
    drawMenu()
  elseif state == "howto" then
    drawHowTo()
  else
    drawGame()
    if state == "paused" then
      drawPaused()
    elseif state == "gameover" then
      drawGameOver()
    end
  end
end

function love.keypressed(key)
  if state == "menu" then
    if key == "up" then
      menuIndex = menuIndex - 1
      if menuIndex < 1 then
        menuIndex = 4
      end
      playSound("select")
    elseif key == "down" then
      menuIndex = menuIndex + 1
      if menuIndex > 4 then
        menuIndex = 1
      end
      playSound("select")
    elseif key == "return" or key == "kpenter" or key == "space" then
      activateMenu()
    elseif key == "escape" then
      love.event.quit()
    end
  elseif state == "howto" then
    if key == "escape" or key == "return" or key == "kpenter" or key == "backspace" then
      state = "menu"
    end
  elseif state == "playing" then
    keysDown[key] = true
    if key == "left" then
      horizontalDir = -1
      dasTimer = 0.18
      arrTimer = 0
      moveHorizontal(-1)
    elseif key == "right" then
      horizontalDir = 1
      dasTimer = 0.18
      arrTimer = 0
      moveHorizontal(1)
    elseif key == "down" then
      softTimer = 0
      softDropStep()
    elseif key == "up" or key == "x" then
      rotatePiece("cw")
    elseif key == "z" then
      rotatePiece("ccw")
    elseif key == "space" then
      hardDrop()
    elseif key == "c" or key == "lshift" or key == "rshift" then
      holdPiece()
    elseif key == "escape" or key == "p" then
      state = "paused"
      pauseIndex = 1
      horizontalDir = 0
    end
  elseif state == "paused" then
    if key == "up" then
      pauseIndex = pauseIndex - 1
      if pauseIndex < 1 then
        pauseIndex = 3
      end
      playSound("select")
    elseif key == "down" then
      pauseIndex = pauseIndex + 1
      if pauseIndex > 3 then
        pauseIndex = 1
      end
      playSound("select")
    elseif key == "return" or key == "kpenter" or key == "space" then
      if pauseIndex == 1 then
        state = "playing"
      elseif pauseIndex == 2 then
        startGame()
      else
        state = "menu"
        playMusic()
      end
    elseif key == "escape" or key == "p" then
      state = "playing"
    end
  elseif state == "gameover" then
    if key == "up" then
      gameoverIndex = gameoverIndex - 1
      if gameoverIndex < 1 then
        gameoverIndex = 2
      end
      playSound("select")
    elseif key == "down" then
      gameoverIndex = gameoverIndex + 1
      if gameoverIndex > 2 then
        gameoverIndex = 1
      end
      playSound("select")
    elseif key == "return" or key == "kpenter" or key == "space" then
      if gameoverIndex == 1 then
        startGame()
      else
        state = "menu"
        playMusic()
      end
    elseif key == "r" then
      startGame()
    elseif key == "escape" then
      state = "menu"
      playMusic()
    end
  end
end

function love.keyreleased(key)
  keysDown[key] = false
  if key == "left" and horizontalDir == -1 then
    horizontalDir = 0
  elseif key == "right" and horizontalDir == 1 then
    horizontalDir = 0
  elseif key == "down" then
    softTimer = 0
  end
end
