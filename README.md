# Conway's Game of Life in LÖVE

An old LÖVE experiment that runs the Game of Life in a shader, so the GPU does the simulation. You can
pause it, step through it, change its speed, draw your own cells, or load well-known patterns such as
glider guns.

![Simulation screenshot](screenshot.png)

With [LÖVE](https://love2d.org/) 11.x installed:

```bash
love .
```

You can also run the packaged
[`conway-shader.love`](https://github.com/lukleh/conway-love2d-shaders/raw/master/conway-shader.love)
file directly.

The window lists the keys. You can also click a cell to toggle it.
