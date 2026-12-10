/*
 * Copyright (c) 2024 Tiny Tapeout LTD
 * SPDX-License-Identifier: Apache-2.0
 * Author: Uri Shaked
 *
 * Bouncing octopus, with extra patterns selected by the input buttons:
 *
 *   ui_in[0]  tile     - repeat the octopus over the whole screen
 *   ui_in[1]  color    - change colour every time the octopus bounces
 *   ui_in[2]  sea      - underwater scene: rolling waves, smooth deep-water
 *                        gradient, sun rays, swaying seaweed, rising bubbles,
 *                        sandy floor; the octopus turns coral-red and bobs
 *   ui_in[3]  checker  - checkerboard background
 *   ui_in[4]  stripes  - scrolling diagonal stripes background
 *   ui_in[5]  rainbow  - animated rainbow octopus
 *   ui_in[6]  fast     - move 2 px per frame instead of 1
 *   ui_in[7]  pause    - freeze the octopus (backgrounds keep moving)
 *
 * If several background buttons are on, stripes beat checker, and checker beats sea.
 */

`default_nettype none

parameter LOGO_SIZE = 128;  // Size of the logo in pixels
parameter DISPLAY_WIDTH = 640;  // VGA display width
parameter DISPLAY_HEIGHT = 480;  // VGA display height

`define COLOR_WHITE 3'd7

module tt_um_ashertan256_octopus (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  // VGA signals
  wire hsync;
  wire vsync;
  reg [1:0] R;
  reg [1:0] G;
  reg [1:0] B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  // Configuration (one button each)
  wire cfg_tile    = ui_in[0];
  wire cfg_color   = ui_in[1];
  wire cfg_sea     = ui_in[2];
  wire cfg_checker = ui_in[3];
  wire cfg_stripes = ui_in[4];
  wire cfg_rainbow = ui_in[5];
  wire cfg_fast    = ui_in[6];
  wire cfg_pause   = ui_in[7];

  // TinyVGA PMOD
  assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Unused outputs assigned to 0.
  assign uio_out = 0;
  assign uio_oe  = 0;

  // Suppress unused signals warning
  wire _unused_ok = &{ena, uio_in};

  reg [9:0] prev_y;

  hvsync_generator vga_sync_gen (
      .clk(clk),
      .reset(~rst_n),
      .hsync(hsync),
      .vsync(vsync),
      .display_on(video_active),
      .hpos(pix_x),
      .vpos(pix_y)
  );

  reg [9:0] logo_left;
  reg [9:0] logo_top;
  reg dir_x;
  reg dir_y;
  reg [7:0] frame_cnt;  // counts frames, drives the animated patterns

  wire pixel_value;
  reg [2:0] color_index;
  wire [5:0] color;

  wire [9:0] x = pix_x - logo_left;
  wire [9:0] y = pix_y - logo_top;
  wire logo_pixels = cfg_tile || (x[9:7] == 0 && y[9:7] == 0);

  bitmap_rom rom1 (
      .x(x[6:0]),
      .y(y[6:0]),
      .pixel(pixel_value)
  );

  // Rainbow: colour changes every 16 rows of the octopus and slowly scrolls
  wire [2:0] rainbow_index = y[6:4] + frame_cnt[6:4];

  palette palette_inst (
      .color_index(cfg_rainbow ? rainbow_index : (cfg_color ? color_index : `COLOR_WHITE)),
      .rrggbb(color)
  );

  // ------------------------------------------------------------------
  // Background patterns (kept dark so the octopus stands out)
  // ------------------------------------------------------------------
  wire [9:0] diag = pix_x + pix_y + {1'b0, frame_cnt, 1'b0};  // moves 2 px per frame
  wire stripe_on  = diag[5];
  wire checker_on = pix_x[5] ^ pix_y[5];

  // --- Sea scene -----------------------------------------------------
  // Everything is built from triangle waves (a counter folded back on
  // itself), so there are no multipliers and no sine tables.

  // Two waves of different length added together look less regular than one.
  wire [9:0] wave_x  = pix_x + {1'b0, frame_cnt, 1'b0};      // short waves, scroll left 2 px/frame
  wire [9:0] wave_x2 = pix_x - {2'b0, frame_cnt};            // long swell, drifts right 1 px/frame
  wire [4:0] tri_a   = wave_x[5]  ? ~wave_x[4:0]  : wave_x[4:0];    // 0..31, 64 px long
  wire [4:0] tri_b   = wave_x2[7] ? ~wave_x2[6:2] : wave_x2[6:2];   // 0..31, 256 px long
  wire [4:0] tri_d   = pix_x[6]   ? ~pix_x[5:1]   : pix_x[5:1];     // still sand dunes

  // Waterline at rows 18..32. It only ever lives in the top 64 rows, so
  // compare just 6 bits there instead of a full 10-bit compare.
  wire [5:0] surface = 6'd18 + {3'b0, tri_a[4:2]} + {3'b0, tri_b[4:2]};
  wire       top64   = (pix_y[9:6] == 4'd0);
  wire       sky     = top64 && (pix_y[5:0] < surface);
  wire       foam    = top64 && (pix_y[5:0] < surface + 6'd2);

  // Sand from row 448 down, with dunes up to 7 rows tall in rows 448..455.
  wire       sand    = (pix_y[8:3] > 6'd56) || ((pix_y[8:3] == 6'd56) && (pix_y[2:0] >= ~tri_d[4:2]));

  // Smooth depth gradient: 16 depth steps shown with 5 blues, using a
  // 2x2 ordered dither to blend neighbouring shades. Band edges follow the swell.
  wire [9:0] wavy_y = pix_y + {5'b0, tri_b};
  wire [3:0] depth  = wavy_y[8:5];
  wire [1:0] bayer  = {pix_x[0] ^ pix_y[0], pix_y[0]};     // 0 2 / 3 1 threshold pattern
  wire [2:0] shade0 = {1'b0, depth[3:2]} + {2'b0, depth[1:0] > bayer};

  // Sun rays: slanted light bands (reusing the stripes' diagonal counter),
  // only in the upper water, one shade lighter.
  wire ray   = (diag[7:6] == 2'b00) && !depth[3] && (shade0 != 3'd0);
  wire [2:0] shade = shade0 - {2'b0, ray};

  // Seaweed: 5 stalks that wiggle, the wiggle travelling up the stalk.
  wire [4:0] sway_ph  = pix_y[7:3] + frame_cnt[6:2];
  wire [3:0] tri_s    = sway_ph[4] ? ~sway_ph[3:0] : sway_ph[3:0];  // 0..15
  wire [9:0] weed_x   = pix_x + {7'b0, tri_s[3:1]};                 // shift 0..7 px
  // stalk heights: tops at rows 320 / 352 / 384 / 416 (small 4-bit compare)
  wire weed = (weed_x[6:3] == 4'd5) && (pix_y[8:5] >= 4'd10 + {2'b0, pix_x[8:7]});

  // Bubbles: round-ish 4x4 dots rising 2 px/frame above each stalk.
  wire [9:0] bub_y  = pix_y + {1'b0, frame_cnt, 1'b0};
  wire corner = ~(pix_x[1] ^ pix_x[0]) & ~(bub_y[1] ^ bub_y[0]);
  wire bubble = (pix_x[6:2] == 5'd11) && (bub_y[5:2] == 4'd0) && !corner && (pix_y < 10'd320);

  // Sand speckles
  wire speck = pix_x[0] & pix_y[0] & (pix_x[3] ^ pix_y[2] ^ pix_x[5]);

  reg [5:0] sea_color;
  always @(*) begin
    if (sky)
      sea_color = 6'b01_10_11;                          // sky
    else if (foam)
      sea_color = 6'b11_11_11;                          // white foam on the waterline
    else if (sand)
      sea_color = speck ? 6'b11_11_10 : 6'b10_10_01;    // sand
    else if (weed)
      sea_color = weed_x[2] ? 6'b00_10_00 : 6'b01_11_01; // two-tone green stalk
    else if (bubble)
      sea_color = 6'b10_11_11;                          // pale bubble
    else
      case (shade)
        3'd0:    sea_color = 6'b00_10_11;
        3'd1:    sea_color = 6'b00_01_11;
        3'd2:    sea_color = 6'b00_01_10;
        3'd3:    sea_color = 6'b00_00_10;
        default: sea_color = 6'b00_00_01;
      endcase
  end

  // In the sea the octopus is its real coral-red (unless colour/rainbow is on)
  wire [5:0] octo_color = (cfg_sea && !cfg_color && !cfg_rainbow) ? 6'b11_01_01 : color;

  reg [5:0] background;  // rrggbb
  always @(*) begin
    if (cfg_stripes)
      background = stripe_on ? 6'b01_00_10 : 6'b00_00_01;    // purple / navy
    else if (cfg_checker)
      background = checker_on ? 6'b01_01_01 : 6'b00_00_00;   // grey / black
    else if (cfg_sea)
      background = sea_color;                             // underwater scene
    else
      background = 6'b00_00_00;                           // black (original)
  end

  // RGB output logic
  always @(posedge clk) begin
    if (~rst_n) begin
      R <= 0;
      G <= 0;
      B <= 0;
    end else begin
      R <= 0;
      G <= 0;
      B <= 0;
      if (video_active) begin
        if (logo_pixels && pixel_value) begin
          R <= octo_color[5:4];
          G <= octo_color[3:2];
          B <= octo_color[1:0];
        end else begin
          R <= background[5:4];
          G <= background[3:2];
          B <= background[1:0];
        end
      end
    end
  end

  // ------------------------------------------------------------------
  // Bouncing logic (once per frame). Uses >= / <= so it works with
  // either step size, even if "fast" is switched at an odd position.
  // ------------------------------------------------------------------
  localparam [9:0] X_MAX = DISPLAY_WIDTH - LOGO_SIZE;   // 512
  localparam [9:0] Y_MAX = DISPLAY_HEIGHT - LOGO_SIZE;  // 352
  wire [9:0] step = cfg_fast ? 10'd2 : 10'd1;

  // In the sea, the octopus bobs instead of bouncing vertically:
  // 16 px down then 16 px up, 1 px every other frame (about one bob per second),
  // while it keeps swimming side to side.
  wire       go_down = cfg_sea ? frame_cnt[5] : dir_y;
  wire [9:0] step_y  = cfg_sea ? {9'b0, frame_cnt[0]} : step;

  always @(posedge clk) begin
    if (~rst_n) begin
      logo_left <= 200;
      logo_top <= 200;
      dir_y <= 0;
      dir_x <= 1;
      color_index <= 0;
      frame_cnt <= 0;
      prev_y <= 0;
    end else begin
      prev_y <= pix_y;
      if (pix_y == 0 && prev_y != pix_y) begin
        frame_cnt <= frame_cnt + 1;
        if (!cfg_pause) begin
          // horizontal
          if (dir_x) begin
            if (logo_left + step >= X_MAX) begin
              logo_left <= X_MAX;
              dir_x <= 0;
              color_index <= color_index + 1;
            end else logo_left <= logo_left + step;
          end else begin
            if (logo_left <= step) begin
              logo_left <= 0;
              dir_x <= 1;
              color_index <= color_index + 1;
            end else logo_left <= logo_left - step;
          end
          // vertical
          if (go_down) begin
            if (logo_top + step_y >= Y_MAX) begin
              logo_top <= Y_MAX;
              dir_y <= 0;
              color_index <= color_index + 1;
            end else logo_top <= logo_top + step_y;
          end else begin
            if (logo_top <= step_y) begin
              logo_top <= 0;
              dir_y <= 1;
              color_index <= color_index + 1;
            end else logo_top <= logo_top - step_y;
          end
        end
      end
    end
  end

endmodule
