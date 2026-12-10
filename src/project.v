/*
 * Copyright (c) 2024 Tiny Tapeout LTD
 * SPDX-License-Identifier: Apache-2.0
 * Author: Uri Shaked
 *
 * Swimming octopus: an octopus swims left and right across an underwater
 * scene, bobbing up and down. The scene has a scrolling waterline with
 * foam, rippling bands of blue that get darker with depth, and a sandy floor.
 *
 * Buttons (each one is only a few gates, to keep the tile small):
 *   ui_in[1:0]  octopus colour: 00 coral, 01 white, 10 yellow, 11 green
 *   ui_in[2]    night: the sea is drawn at half brightness
 *   ui_in[3]    calm: the waves stop moving
 *   ui_in[4]    no bobbing: the octopus stays level
 *   ui_in[5]    mirror: the octopus faces the other way
 *   ui_in[6]    pause: the octopus stops swimming
 *   ui_in[7]    rainbow: colour bands scroll through the octopus
 */

`default_nettype none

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

  localparam [9:0] X_MAX = 10'd640 - 10'd128;  // right-most position of the 128 px octopus

  // VGA signals
  wire hsync;
  wire vsync;
  reg [1:0] R;
  reg [1:0] G;
  reg [1:0] B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  // TinyVGA PMOD
  assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Unused outputs assigned to 0.
  assign uio_out = 0;
  assign uio_oe  = 0;

  // Buttons
  wire [1:0] btn_color   = ui_in[1:0];
  wire       btn_night   = ui_in[2];
  wire       btn_calm    = ui_in[3];
  wire       btn_nobob   = ui_in[4];
  wire       btn_mirror  = ui_in[5];
  wire       btn_pause   = ui_in[6];
  wire       btn_rainbow = ui_in[7];

  // Suppress unused signals warning
  wire _unused_ok = &{ena, uio_in};

  hvsync_generator vga_sync_gen (
      .clk(clk),
      .reset(~rst_n),
      .hsync(hsync),
      .vsync(vsync),
      .display_on(video_active),
      .hpos(pix_x),
      .vpos(pix_y)
  );

  // ------------------------------------------------------------------
  // Octopus position
  // ------------------------------------------------------------------
  reg [9:0] logo_left;
  reg [9:0] logo_top;
  reg       dir_x;       // 1 = swimming right
  reg [5:0] frame_cnt;   // counts frames (wraps every 64), drives all the animation
  reg [9:0] prev_y;

  // Bob: a triangle wave of 0..15, one cycle every 64 frames (about 1 s)
  wire [3:0] bob = frame_cnt[5] ? ~frame_cnt[4:1] : frame_cnt[4:1];

  always @(posedge clk) begin
    if (~rst_n) begin
      logo_left <= 200;
      logo_top  <= 176;
      dir_x     <= 1;
      frame_cnt <= 0;
      prev_y    <= 0;
    end else begin
      prev_y <= pix_y;
      if (pix_y == 0 && prev_y != pix_y) begin   // once per frame
        frame_cnt <= frame_cnt + 1;
        // bob around the middle of the screen (or stay level)
        logo_top  <= 10'd176 + {6'b0, btn_nobob ? 4'd0 : bob};
        // swim left and right, turning at the screen edges (unless paused)
        if (!btn_pause) begin
          if (dir_x) begin
            if (logo_left == X_MAX - 1) dir_x <= 0;
            logo_left <= logo_left + 1;
          end else begin
            if (logo_left == 1) dir_x <= 1;
            logo_left <= logo_left - 1;
          end
        end
      end
    end
  end

  // ------------------------------------------------------------------
  // Octopus bitmap lookup
  // ------------------------------------------------------------------
  wire [9:0] x = pix_x - logo_left;
  wire [9:0] y = pix_y - logo_top;
  wire in_box = (x[9:7] == 0) && (y[9:7] == 0);   // inside the 128x128 box
  wire pixel_value;

  bitmap_rom rom1 (
      .x(x[6:0] ^ {7{btn_mirror}}),   // mirror: read the bitmap right-to-left
      .y(y[6:0]),
      .pixel(pixel_value)
  );

  // ------------------------------------------------------------------
  // Water scene (no multipliers, no tables: just a folded counter)
  // ------------------------------------------------------------------
  // One wave, scrolling left 2 px per frame: a triangle 0..31, 64 px long
  // (calm: the wave stops scrolling)
  wire [4:0] wave_t = btn_calm ? 5'd0 : frame_cnt[4:0];
  wire [5:0] wave_x = pix_x[5:0] + {wave_t, 1'b0};           // only 6 bits needed
  wire [4:0] tri_a  = wave_x[5] ? ~wave_x[4:0] : wave_x[4:0];

  // Waterline at rows 24..31 (only compares the low 6 bits, in the top 64 rows)
  wire [5:0] surface = 6'd24 + {3'b0, tri_a[4:2]};
  wire       top64   = (pix_y[9:6] == 4'd0);
  wire       sky     = top64 && (pix_y[5:0] < surface);
  wire       foam    = top64 && (pix_y[5:0] < surface + 6'd2);

  // Flat sandy floor from row 448 down
  wire       sand    = (pix_y[8:6] == 3'b111);

  // 4 depth bands; their edges are bent by the same moving wave so the sea ripples
  wire [8:0] wavy_y = pix_y[8:0] + {4'b0, tri_a};   // only bits [8:7] are used
  wire _unused_wavy = &wavy_y[6:0];                 // mark the low bits as deliberately unused

  reg [5:0] sea_color;  // rrggbb
  always @(*) begin
    if (sky)
      sea_color = 6'b01_10_11;                 // sky
    else if (foam)
      sea_color = 6'b11_11_11;                 // white foam on the waterline
    else if (sand)
      sea_color = 6'b10_10_01;                 // sand
    else
      case (wavy_y[8:7])
        2'd0:    sea_color = 6'b00_10_11;      // shallow
        2'd1:    sea_color = 6'b00_01_11;
        2'd2:    sea_color = 6'b00_01_10;
        default: sea_color = 6'b00_00_10;      // deep
      endcase
  end

  // Night: halve every colour channel (11->01, 10->01, 01->00) - just wiring
  wire [5:0] sea_out = btn_night ? {1'b0, sea_color[5], 1'b0, sea_color[3], 1'b0, sea_color[1]}
                                 : sea_color;

  // Octopus colour: chosen by the buttons, or rainbow bands (32 rows each)
  // that scroll down through the octopus.
  wire [1:0] color_sel = btn_rainbow ? (y[6:5] + frame_cnt[5:4]) : btn_color;
  // (a continuous assign, so simulators evaluate it even when the buttons
  //  never change - an always @(*) block would stay undefined until one does)
  wire [5:0] octo_color = (color_sel == 2'd0) ? 6'b11_01_01 :   // coral
                          (color_sel == 2'd1) ? 6'b11_11_11 :   // white
                          (color_sel == 2'd2) ? 6'b11_11_00 :   // yellow
                                                6'b01_11_01;    // green

  // ------------------------------------------------------------------
  // RGB output (registered)
  // ------------------------------------------------------------------
  always @(posedge clk) begin
    if (~rst_n) begin
      {R, G, B} <= 6'b0;
    end else if (!video_active) begin
      {R, G, B} <= 6'b0;
    end else if (in_box && pixel_value) begin
      {R, G, B} <= octo_color;
    end else begin
      {R, G, B} <= sea_out;
    end
  end

endmodule
