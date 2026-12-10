<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A pixel-art octopus (holding a laptop and a wrench) swims around a 640x480 @ 60 Hz VGA screen.

- `hvsync_generator` produces the VGA timing from the 25.175 MHz clock and gives the current
  beam position (`pix_x`, `pix_y`).
- The octopus is a 128x128, 1-bit-per-pixel bitmap stored in `bitmap_rom` (converted from a PNG).
  For each pixel, the design subtracts the octopus's position from the beam position and looks up
  that bit in the ROM.
- Once per frame, the octopus moves 1 px (or 2 px in fast mode) diagonally and bounces off the
  screen edges, like a screensaver.
- Background patterns are computed on the fly from the beam position and a frame counter.
  There is no frame buffer. The sea scene uses triangle waves (a counter folded back on itself)
  for the waves, a 2x2 ordered dither to blend 5 shades of blue into a smooth gradient, slanted
  sun rays, swaying seaweed, rising bubbles and a speckled sandy floor. In the sea, the octopus
  turns coral-red and bobs up and down while it swims side to side.

## How to test

Connect a [Tiny VGA PMOD](https://github.com/mole99/tiny-vga) to the output pins and a VGA
monitor to the PMOD. Set the clock to 25.175 MHz and reset the design. The octopus appears
in white on black and starts bouncing.

Use the input switches to change what you see:

| Input    | Effect                                                                 |
|----------|------------------------------------------------------------------------|
| `ui[0]`  | Tile: repeat the octopus over the whole screen                         |
| `ui[1]`  | Change the octopus colour every time it bounces                        |
| `ui[2]`  | Underwater sea scene (waves, sun rays, seaweed, bubbles); octopus bobs |
| `ui[3]`  | Checkerboard background                                                |
| `ui[4]`  | Scrolling diagonal stripes background                                  |
| `ui[5]`  | Animated rainbow octopus                                               |
| `ui[6]`  | Fast: move 2 px per frame instead of 1                                 |
| `ui[7]`  | Pause the octopus (backgrounds keep moving)                            |

If several background switches are on, stripes win over checkerboard, and checkerboard wins over
the sea scene.

## External hardware

[Tiny VGA PMOD](https://github.com/mole99/tiny-vga) on the output pins, and a VGA monitor.
