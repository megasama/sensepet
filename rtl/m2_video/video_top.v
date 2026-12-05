// =============================================================================
// video_top.v  —  เจ้าของ: Tamagochi (M2)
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
    // Snapshot game data at frame boundary; first frame captures on startup.
    // All inputs come from team's 100MHz domain, no generated clock.
    wire [9:0] hcount, vcount;
    wire raw_hs, raw_vs, active, frame_end;
    reg [2:0] hs_pipe, vs_pipe;
    reg first_frame;
    wire [11:0] rgb;
    vga_sync u_sync (.clk(clk), .rst(rst), .pix_ce(pix_ce),
        .hcount(hcount), .vcount(vcount), .hsync(raw_hs), .vsync(raw_vs),
        .active(active), .frame_end(frame_end));
    reg f_blink;
    reg [`ST_W-1:0] f_game_state;
    reg f_setup_phase;
    reg [`STAT_W-1:0] f_hunger;
    reg [`STAT_W-1:0] f_happiness;
    reg [`STAT_W-1:0] f_health;
    reg [`EMO_W-1:0] f_emotion;
    reg [`MENU_W-1:0] f_menu_sel;
    reg [`COLOR_W-1:0] f_pet_color;
    reg [`NAME_W-1:0] f_name_chars;
    reg [2:0] f_name_cursor;
    reg [`ANIM_W-1:0] f_anim_id;
    reg f_dizzy_active;
    reg [`TLVL_W-1:0] f_temp_level;
    reg f_critical_active;
    reg [5:0] f_countdown_sec;
    reg [13:0] f_age_days;
    reg [1:0] f_icu_round;
    reg [1:0] f_expr_nvars;
    reg [`VAR_W-1:0] f_expr_v0;
    reg [`VAR_W-1:0] f_expr_v1;
    reg [`VAR_W-1:0] f_expr_v2;
    reg [`OP_W-1:0] f_expr_op1;
    reg [`OP_W-1:0] f_expr_op2;
    reg f_expr_target;
    reg [15:0] f_sw;
    always @(posedge clk) begin
        if (rst) begin
            first_frame <= 1;
            f_blink <= 0;
            f_game_state <= 0;
            f_setup_phase <= 0;
            f_hunger <= 0;
            f_happiness <= 0;
            f_health <= 0;
            f_emotion <= 0;
            f_menu_sel <= 0;
            f_pet_color <= 0;
            f_name_chars <= 0;
            f_name_cursor <= 0;
            f_anim_id <= 0;
            f_dizzy_active <= 0;
            f_temp_level <= 0;
            f_critical_active <= 0;
            f_countdown_sec <= 0;
            f_age_days <= 0;
            f_icu_round <= 0;
            f_expr_nvars <= 0;
            f_expr_v0 <= 0;
            f_expr_v1 <= 0;
            f_expr_v2 <= 0;
            f_expr_op1 <= 0;
            f_expr_op2 <= 0;
            f_expr_target <= 0;
            f_sw <= 0;
        end else if (first_frame || frame_end) begin
            first_frame <= 0;
            f_blink <= blink;
            f_game_state <= game_state;
            f_setup_phase <= setup_phase;
            f_hunger <= hunger;
            f_happiness <= happiness;
            f_health <= health;
            f_emotion <= emotion;
            f_menu_sel <= menu_sel;
            f_pet_color <= pet_color;
            f_name_chars <= name_chars;
            f_name_cursor <= name_cursor;
            f_anim_id <= anim_id;
            f_dizzy_active <= dizzy_active;
            f_temp_level <= temp_level;
            f_critical_active <= critical_active;
            f_countdown_sec <= countdown_sec;
            f_age_days <= age_days;
            f_icu_round <= icu_round;
            f_expr_nvars <= expr_nvars;
            f_expr_v0 <= expr_v0;
            f_expr_v1 <= expr_v1;
            f_expr_v2 <= expr_v2;
            f_expr_op1 <= expr_op1;
            f_expr_op2 <= expr_op2;
            f_expr_target <= expr_target;
            f_sw <= sw;
        end
    end
    // Scene, glyph and ROM pipeline = three 100MHz clocks. Align sync.
    always @(posedge clk) begin
        if (rst) begin hs_pipe <= 3'b111; vs_pipe <= 3'b111; end
        else begin hs_pipe <= {hs_pipe[1:0],raw_hs}; vs_pipe <= {vs_pipe[1:0],raw_vs}; end
    end
    renderer u_renderer (
        .clk(clk), .rst(rst), .active(active), .x(hcount), .y(vcount),
        .blink(f_blink),
        .game_state(f_game_state),
        .setup_phase(f_setup_phase),
        .hunger(f_hunger),
        .happiness(f_happiness),
        .health(f_health),
        .emotion(f_emotion),
        .menu_sel(f_menu_sel),
        .pet_color(f_pet_color),
        .name_chars(f_name_chars),
        .name_cursor(f_name_cursor),
        .anim_id(f_anim_id),
        .dizzy_active(f_dizzy_active),
        .temp_level(f_temp_level),
        .critical_active(f_critical_active),
        .countdown_sec(f_countdown_sec),
        .age_days(f_age_days),
        .icu_round(f_icu_round),
        .expr_nvars(f_expr_nvars),
        .expr_v0(f_expr_v0),
        .expr_v1(f_expr_v1),
        .expr_v2(f_expr_v2),
        .expr_op1(f_expr_op1),
        .expr_op2(f_expr_op2),
        .expr_target(f_expr_target),
        .sw(f_sw),
        .rgb(rgb)
    );
    assign {vga_r, vga_g, vga_b} = rgb;
    assign vga_hs = hs_pipe[2];
    assign vga_vs = vs_pipe[2];
endmodule
`default_nettype wire
