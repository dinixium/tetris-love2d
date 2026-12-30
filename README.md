# tetris-love2d

A complete Tetris game built with LOVE2D and Lua.

## Features

- 7-bag randomizer with a three-piece next queue
- Hold piece, ghost piece, wall kicks, DAS/ARR movement
- Soft drop, hard drop, combos, levels, and increasing speed
- Main menu, instructions, pause menu, and game-over screen
- Persistent high score
- Chiptune music, sound effects, particles, and screen shake

## Run

Install LOVE2D 11.x, then run from the project root:

```sh
love .
```

## Controls

- **Left / Right:** Move
- **Down:** Soft drop
- **Up / X:** Rotate clockwise
- **Z:** Rotate counterclockwise
- **Space:** Hard drop
- **C / Shift:** Hold piece
- **P / Esc:** Pause
- **Enter:** Confirm menu selection

## Project structure

- `main.lua` — game logic, rendering, audio, and menus
- `conf.lua` — LOVE2D window configuration
- `assets/sounds/` — generated chiptune music and sound effects
