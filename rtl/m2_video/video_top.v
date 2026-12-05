// =============================================================================
// video_top.v  —  เจ้าของ: Kanyapetch (M2)
// -----------------------------------------------------------------------------
// ทุกอย่างที่ขึ้นจอ VGA 640x480 @ 60 Hz (pixel 25 MHz = pix_ce)
// ภายในแนะนำให้แยกเป็น (พอร์ตภายในเปลี่ยนได้ตามสะดวก M2):
//   vga_sync.v     : hcount 0..799, vcount 0..524, hsync/vsync (active-low), active
//   renderer.v     : เลือกสีพิกเซลตาม game_state (title / setup / game / ICU / dead)
//   sprite_rom.v   : pixel-art ของ pet จากไฟล์ .mem ใน rtl/m2_video/mem/
//   font_rom.v     : ตัวอักษร 8x8 (A-Z, 0-9, สัญลักษณ์ที่ใช้)
// ข้อตกลงเวลา (testbench tb_frame_dump พึ่งข้อนี้):
//   hcount 0..639 / vcount 0..479 = พื้นที่ภาพ, hsync ช่วง hcount 656..751,
//   vsync ช่วง vcount 490..491, นอกพื้นที่ภาพต้องส่งสีดำ (0)
//
// ทุก input เป็นค่าที่ "ค้าง" อยู่แล้ว อ่านได้ทุก pixel ไม่ต้องจับเวลา
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ตของ video_top
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module video_top (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 pix_ce,
    input  wire                 blink,
    // สถานะเกม
    input  wire [`ST_W-1:0]     game_state,
    input  wire                 setup_phase,
    input  wire [`STAT_W-1:0]   hunger,
    input  wire [`STAT_W-1:0]   happiness,
    input  wire [`STAT_W-1:0]   health,
    input  wire [`EMO_W-1:0]    emotion,
    input  wire [`MENU_W-1:0]   menu_sel,
    input  wire [`COLOR_W-1:0]  pet_color,
    input  wire [`NAME_W-1:0]   name_chars,
    input  wire [2:0]           name_cursor,
    input  wire [`ANIM_W-1:0]   anim_id,
    input  wire                 dizzy_active,
    input  wire [`TLVL_W-1:0]   temp_level,      // Warm = หน้าอึดอัด, Hot = เหงื่อ
    input  wire                 critical_active,
    input  wire [5:0]           countdown_sec,
    input  wire [13:0]          age_days,
    // หน้า ICU
    input  wire [1:0]           icu_round,
    input  wire [1:0]           expr_nvars,
    input  wire [`VAR_W-1:0]    expr_v0,
    input  wire [`VAR_W-1:0]    expr_v1,
    input  wire [`VAR_W-1:0]    expr_v2,
    input  wire [`OP_W-1:0]     expr_op1,
    input  wire [`OP_W-1:0]     expr_op2,
    input  wire                 expr_target,
    input  wire [15:0]          sw,              // โชว์สถานะสวิตช์ 16 ตัวบนจอ ICU
    // VGA
    output wire [3:0]           vga_r,
    output wire [3:0]           vga_g,
    output wire [3:0]           vga_b,
    output wire                 vga_hs,
    output wire                 vga_vs
);
    // TODO (Kanyapetch): เขียนจริงแทนบรรทัดข้างล่าง (ตอนนี้ไม่มีสัญญาณภาพ)
    assign vga_r  = 4'h0;
    assign vga_g  = 4'h0;
    assign vga_b  = 4'h0;
    assign vga_hs = 1'b1;
    assign vga_vs = 1'b1;
endmodule

`default_nettype wire
