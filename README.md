# Conway's Game of Life in LÖVE

An old LÖVE / shader experiment that uses the GPU as the simulation engine for
a cellular automaton.

The project has been lightly updated so it runs against current LÖVE 11.x
instead of relying on pre-11 APIs.

## Run

With LÖVE 11.x installed:

```bash
love .
```

You can also run the packaged
[`conway-shader.love`](https://github.com/lukleh/conway-love2d-shaders/raw/master/conway-shader.love)
file directly.

## Controls

- `space`: pause or resume
- `enter`: advance a single generation
- `[` / `]` or up/down: decrease or increase simulation speed
- `r`: reseed with a random board
- `c`: clear the board
- `f`: toggle fullscreen
- mouse click: toggle a cell
- click a pattern button: clear the board and load a preset
- `q`: quit

## Modernization notes

- Color handling was updated for the LÖVE 11.x `0..1` color range.
- Canvas creation now uses the current settings-table API.
- If `rgba16f` canvases are not supported, the code falls back to a normal
  canvas format.
- Legacy APIs that break on modern LÖVE, such as `setPointStyle`,
  `Canvas:getPixel`, and `Canvas:clear`, were replaced with current equivalents.
- Simulation speed is now decoupled from the frame rate, so it no longer runs
  at one generation per rendered frame.
- The shader rule has been normalized to standard Conway Life (`B3/S23`) so the
  included classic presets behave as expected.
- The repo stays intentionally small; this is still a compact demo, not a full
  engine or framework example.

## Screenshot

![Simulation screenshot](screenshot.PNG)
