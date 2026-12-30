# tetris-love2d

A complete Tetris game built with LOVE2D and Lua.

## Features

- 7-bag randomizer with a three-piece next queue
- Hold piece, ghost piece, wall kicks, DAS/ARR movement
- Soft drop, hard drop, combos, levels, and increasing speed
- Main menu with repeating multi-row background animation, instructions, pause menu, and game-over screen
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

## Releases

GitHub Actions builds these artifacts:

- `tetris-source.tar.gz` — complete source tarball
- `tetris.love` — LOVE2D game package
- `tetris-linux-x86_64.AppImage` — Linux x86_64 AppImage
- `tetris-windows-x86_64.zip` — Windows x64 executable package
- `tetris-macos-universal.zip` — macOS universal2 app package
- `SHA256SUMS` — artifact checksums

Push a `v1.0.0` tag to publish a GitHub release. The packages are unsigned; macOS may require codesigning or right-click **Open** on first launch.

To build the artifacts locally on Linux with network access:

```sh
lua5.1 .github/scripts/build_release.lua --output dist
```

## Project structure

- `main.lua` — game logic, rendering, audio, and menus
- `conf.lua` — LOVE2D window configuration
- `assets/sounds/` — generated chiptune music and sound effects
- `.github/scripts/build_release.lua` — pure Lua release packaging
- `.github/workflows/release.yml` — CI and release automation
