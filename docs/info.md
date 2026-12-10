<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A pixel-art octopus (holding a laptop and a wrench) swims left and right across an
underwater scene on a 640x480 @ 60 Hz VGA screen, bobbing up and down as it goes.

- `hvsync_generator` produces the VGA timing from the 25.175 MHz clock and gives the current
  beam position (`pix_x`, `pix_y`).
- The octopus is a 128x128, 1-bit-per-pixel bitmap stored in `bitmap_rom` (converted from a PNG).
  For each pixel, the design subtracts the octopus's position from the beam position and looks up
  that bit in the ROM.
- Once per frame, the octopus moves 1 px sideways (turning at the screen edges), and its height
  follows a triangle wave so it bobs about once a second.
- The water is computed on the fly from the beam position and a frame counter; there is no frame
  buffer. A triangle wave (a counter folded back on itself) makes a scrolling waterline with
  foam, and the same wave bends four bands of blue that get darker with depth, so the whole sea
  ripples. A sandy floor runs along the bottom.

## How to test

Connect a [Tiny VGA PMOD](https://github.com/mole99/tiny-vga) to the output pins and a VGA
monitor to the PMOD. Set the clock to 25.175 MHz and reset the design. The underwater scene
appears and the coral octopus starts swimming.

Use the input switches to change what you see:

| Input          | Effect                                                     |
|----------------|------------------------------------------------------------|
| `ui[1:0]`      | Octopus colour: 00 coral, 01 white, 10 yellow, 11 green    |
| `ui[2]`        | Night: the sea is drawn at half brightness                 |
| `ui[3]`        | Calm: the waves stop moving                                |
| `ui[4]`        | No bobbing: the octopus stays level                        |
| `ui[5]`        | Mirror: the octopus faces the other way                    |
| `ui[6]`        | Pause: the octopus stops swimming (it still bobs)          |
| `ui[7]`        | Rainbow: colour bands scroll through the octopus           |

## External hardware

[Tiny VGA PMOD](https://github.com/mole99/tiny-vga) on the output pins, and a VGA monitor.
