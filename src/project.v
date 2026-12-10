/*
 * Copyright (c) 2024 Tiny Tapeout LTD
 * SPDX-License-Identifier: Apache-2.0
 * Author: Uri Shaked
 *
 * Swimming octopus: a coral-red octopus swims left and right across an
 * underwater scene, bobbing up and down. The scene has a scrolling
 * waterline with foam, rippling bands of blue that get darker with depth,
 * and a sandy floor. No inputs are used.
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

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in, uio_in};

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
        logo_top  <= 10'd176 + {6'b0, bob};      // bob around the middle of the screen
        // swim left and right, turning at the screen edges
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

  // ------------------------------------------------------------------
  // Octopus bitmap lookup
  // ------------------------------------------------------------------
  wire [9:0] x = pix_x - logo_left;
  wire [9:0] y = pix_y - logo_top;
  wire in_box = (x[9:7] == 0) && (y[9:7] == 0);   // inside the 128x128 box
  wire pixel_value;

  bitmap_rom rom1 (
      .x(x[6:0]),
      .y(y[6:0]),
      .pixel(pixel_value)
  );

  // ------------------------------------------------------------------
  // Water scene (no multipliers, no tables: just a folded counter)
  // ------------------------------------------------------------------
  // One wave, scrolling left 2 px per frame: a triangle 0..31, 64 px long
  wire [5:0] wave_x = pix_x[5:0] + {frame_cnt[4:0], 1'b0};  // only 6 bits needed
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

  // ------------------------------------------------------------------
  // RGB output (registered)
  // ------------------------------------------------------------------
  always @(posedge clk) begin
    if (~rst_n) begin
      {R, G, B} <= 6'b0;
    end else if (!video_active) begin
      {R, G, B} <= 6'b0;
    end else if (in_box && pixel_value) begin
      {R, G, B} <= 6'b11_01_01;                // coral-red octopus
    end else begin
      {R, G, B} <= sea_color;
    end
  end

endmodule
