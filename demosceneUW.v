/*
 * Copyright (c) 2024 Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_vga_example(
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
  wire [1:0] R;
  wire [1:0] G;
  wire [1:0] B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  // TinyVGA PMOD
  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Unused outputs assigned to 0.
  assign uio_out = 8'h00;
  assign uio_oe  = 8'h00;

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in, uio_in};

  // Frame counter (matches your reference: increments on vsync)
  reg [9:0] counter;
  always @(posedge vsync or negedge rst_n) begin
    if (~rst_n) counter <= 10'd0;
    else        counter <= counter + 10'd1;
  end

  // VGA timing generator (from starter)
  hvsync_generator hvsync_gen(
    .clk(clk),
    .reset(~rst_n),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x),
    .vpos(pix_y)
  );

  // ------------------------------------------------------------
  // Simple animated background like your reference (no heavy ops)
  // ------------------------------------------------------------
  wire [9:0] moving_x = pix_x + counter;

  // ------------------------------------------------------------
  // 5x7 TEXT: "UWATERLOO ENGINEERING" (text-only, cheap logic)
  // ------------------------------------------------------------
  // 5x7 font drawn inside a 6x8 cell (one px spacing col/row)
  localparam integer TEXT_SCALE = 4;   // power-of-two (>>2)
  localparam integer CELL_W     = 6;   // 5 + 1 spacing
  localparam integer CELL_H     = 8;   // 7 + 1 spacing
  localparam integer TEXT_LEN   = 21;  // "UWATERLOO ENGINEERING"

  // Scaled sizes (no mult at runtime; these are constants)
  localparam integer S_CELL_W   = CELL_W * TEXT_SCALE; // 24
  localparam integer S_CELL_H   = CELL_H * TEXT_SCALE; // 32
  localparam integer TEXT_PIX_W = TEXT_LEN * S_CELL_W; // 504
  localparam integer TEXT_PIX_H = S_CELL_H;            // 32

  // Center horizontally: (640 - 504)/2 = 68; place low on screen
  localparam integer TEXT_X0    = 68;
  localparam integer TEXT_Y0    = 360;

  // In text bounding box?
  wire in_text_box = video_active &&
                     (pix_x >= TEXT_X0) && (pix_x < (TEXT_X0 + TEXT_PIX_W)) &&
                     (pix_y >= TEXT_Y0) && (pix_y < (TEXT_Y0 + TEXT_PIX_H));

  // Divide by 4 via >>2 to get into 6x8 "unscaled" cell space
  wire [9:0] tx = (pix_x - TEXT_X0) >> 2; // 0..503/4 -> 0..125
  wire [9:0] ty = (pix_y - TEXT_Y0) >> 2; // 0..31/4  -> 0..7

  // We need char_idx = tx / 6, gx = tx % 6, gy = ty
  // Avoid / and % by a small compare ladder over 6-wide buckets.
  reg [5:0] char_idx; // 0..20
  reg [2:0] gx;       // 0..5
  wire [2:0] gy = ty[2:0]; // 0..7

  always @(*) begin
    // defaults
    char_idx = 6'd0;
    gx       = tx[2:0];

    // 21 cells, each width 6 in tx-space (0..125)
    if      (tx <   6) begin char_idx= 6'd0;  gx = tx -   0; end
    else if (tx <  12) begin char_idx= 6'd1;  gx = tx -   6; end
    else if (tx <  18) begin char_idx= 6'd2;  gx = tx -  12; end
    else if (tx <  24) begin char_idx= 6'd3;  gx = tx -  18; end
    else if (tx <  30) begin char_idx= 6'd4;  gx = tx -  24; end
    else if (tx <  36) begin char_idx= 6'd5;  gx = tx -  30; end
    else if (tx <  42) begin char_idx= 6'd6;  gx = tx -  36; end
    else if (tx <  48) begin char_idx= 6'd7;  gx = tx -  42; end
    else if (tx <  54) begin char_idx= 6'd8;  gx = tx -  48; end
    else if (tx <  60) begin char_idx= 6'd9;  gx = tx -  54; end // space
    else if (tx <  66) begin char_idx= 6'd10; gx = tx -  60; end
    else if (tx <  72) begin char_idx= 6'd11; gx = tx -  66; end
    else if (tx <  78) begin char_idx= 6'd12; gx = tx -  72; end
    else if (tx <  84) begin char_idx= 6'd13; gx = tx -  78; end
    else if (tx <  90) begin char_idx= 6'd14; gx = tx -  84; end
    else if (tx <  96) begin char_idx= 6'd15; gx = tx -  90; end
    else if (tx < 102) begin char_idx= 6'd16; gx = tx -  96; end
    else if (tx < 108) begin char_idx= 6'd17; gx = tx - 102; end
    else if (tx < 114) begin char_idx= 6'd18; gx = tx - 108; end
    else if (tx < 120) begin char_idx= 6'd19; gx = tx - 114; end
    else if (tx < 126) begin char_idx= 6'd20; gx = tx - 120; end
    else begin
      char_idx = 6'd20; gx = 3'd5;
    end
  end

  // Only draw inside the 5x7 area (exclude spacing col/row)
  wire in_glyph_area = in_text_box && (gx < 3'd5) && (gy < 3'd7);

  // Map char_idx -> small code for glyph ROM
  // codes: 0=' ' 1='A' 2='E' 3='G' 4='I' 5='L' 6='N' 7='O' 8='R' 9='T' 10='U' 11='W'
  reg [4:0] code;
  always @(*) begin
    case (char_idx)
      // "UWATERLOO"
      6'd0:  code = 5'd10; // U
      6'd1:  code = 5'd11; // W
      6'd2:  code = 5'd1;  // A
      6'd3:  code = 5'd9;  // T
      6'd4:  code = 5'd2;  // E
      6'd5:  code = 5'd8;  // R
      6'd6:  code = 5'd5;  // L
      6'd7:  code = 5'd7;  // O
      6'd8:  code = 5'd7;  // O
      6'd9:  code = 5'd0;  // space
      // "ENGINEERING"
      6'd10: code = 5'd2;  // E
      6'd11: code = 5'd6;  // N
      6'd12: code = 5'd3;  // G
      6'd13: code = 5'd4;  // I
      6'd14: code = 5'd6;  // N
      6'd15: code = 5'd2;  // E
      6'd16: code = 5'd2;  // E
      6'd17: code = 5'd8;  // R
      6'd18: code = 5'd4;  // I
      6'd19: code = 5'd6;  // N
      6'd20: code = 5'd3;  // G
      default: code = 5'd0;
    endcase
  end

  // 5x7 uppercase glyph ROM (bit[4] = leftmost pixel)
  reg [4:0] row_bits;
  always @(*) begin
    case (code)
      5'd0:  row_bits = 5'b00000; // (space, any row)

      // A
      5'd1:  case (gy)
               0: row_bits = 5'b01110;
               1: row_bits = 5'b10001;
               2: row_bits = 5'b10001;
               3: row_bits = 5'b11111;
               4: row_bits = 5'b10001;
               5: row_bits = 5'b10001;
               default: row_bits = 5'b10001;
             endcase

      // E
      5'd2:  case (gy)
               0: row_bits = 5'b11111;
               1: row_bits = 5'b10000;
               2: row_bits = 5'b11110;
               3: row_bits = 5'b10000;
               4: row_bits = 5'b10000;
               5: row_bits = 5'b10000;
               default: row_bits = 5'b11111;
             endcase

      // G
      5'd3:  case (gy)
               0: row_bits = 5'b01111;
               1: row_bits = 5'b10000;
               2: row_bits = 5'b10000;
               3: row_bits = 5'b10111;
               4: row_bits = 5'b10001;
               5: row_bits = 5'b10001;
               default: row_bits = 5'b01111;
             endcase

      // I
      5'd4:  case (gy)
               0: row_bits = 5'b11111;
               1: row_bits = 5'b00100;
               2: row_bits = 5'b00100;
               3: row_bits = 5'b00100;
               4: row_bits = 5'b00100;
               5: row_bits = 5'b00100;
               default: row_bits = 5'b11111;
             endcase

      // L
      5'd5:  case (gy)
               0: row_bits = 5'b10000;
               1: row_bits = 5'b10000;
               2: row_bits = 5'b10000;
               3: row_bits = 5'b10000;
               4: row_bits = 5'b10000;
               5: row_bits = 5'b10000;
               default: row_bits = 5'b11111;
             endcase

      // N
      5'd6:  case (gy)
               0: row_bits = 5'b10001;
               1: row_bits = 5'b11001;
               2: row_bits = 5'b10101;
               3: row_bits = 5'b10011;
               4: row_bits = 5'b10001;
               5: row_bits = 5'b10001;
               default: row_bits = 5'b10001;
             endcase

      // O
      5'd7:  case (gy)
               0: row_bits = 5'b01110;
               1: row_bits = 5'b10001;
               2: row_bits = 5'b10001;
               3: row_bits = 5'b10001;
               4: row_bits = 5'b10001;
               5: row_bits = 5'b10001;
               default: row_bits = 5'b01110;
             endcase

      // R
      5'd8:  case (gy)
               0: row_bits = 5'b11110;
               1: row_bits = 5'b10001;
               2: row_bits = 5'b10001;
               3: row_bits = 5'b11110;
               4: row_bits = 5'b10100;
               5: row_bits = 5'b10010;
               default: row_bits = 5'b10001;
             endcase

      // T
      5'd9:  case (gy)
               0: row_bits = 5'b11111;
               1: row_bits = 5'b00100;
               2: row_bits = 5'b00100;
               3: row_bits = 5'b00100;
               4: row_bits = 5'b00100;
               5: row_bits = 5'b00100;
               default: row_bits = 5'b00100;
             endcase

      // U
      5'd10: case (gy)
               0: row_bits = 5'b10001;
               1: row_bits = 5'b10001;
               2: row_bits = 5'b10001;
               3: row_bits = 5'b10001;
               4: row_bits = 5'b10001;
               5: row_bits = 5'b10001;
               default: row_bits = 5'b01110;
             endcase

      // W
      5'd11: case (gy)
               0: row_bits = 5'b10001;
               1: row_bits = 5'b10001;
               2: row_bits = 5'b10001;
               3: row_bits = 5'b10101;
               4: row_bits = 5'b10101;
               5: row_bits = 5'b10101;
               default: row_bits = 5'b01010;
             endcase

      default: row_bits = 5'b00000;
    endcase
  end

  wire glyph_on  = in_glyph_area && row_bits[4 - gx];
  wire gold_text = glyph_on && (char_idx < 6'd9);
  wire white_text= glyph_on && (char_idx >= 6'd10);

  // ----------------------------------------------------------------
  // Final color: keep your background stripes; overlay text colors
  // ----------------------------------------------------------------
  reg [1:0] r_col, g_col, b_col;
  always @(*) begin
    if (!video_active) begin
      r_col = 2'b00; g_col = 2'b00; b_col = 2'b00;
    end else begin
      // Background stripes (exact style from your reference)
      r_col = {moving_x[5], pix_y[2]};
      g_col = {moving_x[6], pix_y[2]};
      b_col = {moving_x[7], pix_y[5]};

      // Text overlays
      if (gold_text) begin
        r_col = 2'b11; g_col = 2'b11; b_col = 2'b00; // gold
      end else if (white_text) begin
        r_col = 2'b11; g_col = 2'b11; b_col = 2'b11; // white
      end
    end
  end

  assign R = video_active ? r_col : 2'b00;
  assign G = video_active ? g_col : 2'b00;
  assign B = video_active ? b_col : 2'b00;

endmodule
