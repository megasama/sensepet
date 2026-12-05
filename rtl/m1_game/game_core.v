// =============================================================================
// game_core.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// สมองของเกม: state machine หลัก, stat, เมนู, ตั้งชื่อ/สี, sleep, ICU, ตาย, Game Reset
// ภายในแนะนำให้แยกเป็น (พอร์ตภายในเปลี่ยนได้ตามสะดวก M1):
//   game_fsm.v      : TITLE -> SETUP -> AWAKE <-> SLEEP -> ICU -> DEAD
//   stat_engine.v   : Hunger / Happiness / Health + age
//   icu_logic.v     : countdown, รอบ ICU, ตรวจคำตอบจากสวิตช์
//   emotion_logic.v : เลือก emotion ตามลำดับ Sick > Dizzy > Hungry > Sleepy > Happy
//
// Game Reset: ทำภายในโมดูลนี้เอง (ตอน ST_DEAD กด BTNC) ห้ามส่งออกไปรีเซ็ต sensor/VGA
// ทุกตัวเลขกฎเกมให้ใช้ค่าใน sensepet_defs.vh
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ตของ game_core
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module game_core (
    input  wire                 clk,
    input  wire                 rst,             // sys_rst
    // เวลา
    input  wire                 game_tick,
    input  wire                 tick_10hz,
    input  wire                 tick_1hz,
    // ผู้เล่น
    input  wire [4:0]           btn_pulse,
    input  wire [4:0]           btn_level,
    input  wire [15:0]          sw,
    // sensor (ผ่าน sensor_mux แล้ว)
    input  wire [`TLVL_W-1:0]   temp_level,
    input  wire                 shake_event,
    input  wire [`SHAKE_W-1:0]  shake_level,
    input  wire [6:0]           shake_amt,
    // โจทย์ ICU จาก icu_expr_gen
    input  wire                 expr_ready,
    input  wire [1:0]           expr_nvars,
    input  wire [`VAR_W-1:0]    expr_v0,
    input  wire [`VAR_W-1:0]    expr_v1,
    input  wire [`VAR_W-1:0]    expr_v2,
    input  wire [`OP_W-1:0]     expr_op1,
    input  wire [`OP_W-1:0]     expr_op2,
    input  wire                 expr_target,
    output wire                 expr_gen_start,  // pulse: ขอโจทย์ข้อใหม่
    // ไป clock_tick_gen
    output wire                 fast_mode,       // = BTNU ค้าง และอยู่ใน AWAKE/SLEEP
    // สถานะเกม (ไปจอ / LED / 7-seg)
    output wire [`ST_W-1:0]     game_state,
    output wire                 setup_phase,     // `SETUP_NAME / `SETUP_COLOR
    output wire [`STAT_W-1:0]   hunger,
    output wire [`STAT_W-1:0]   happiness,
    output wire [`STAT_W-1:0]   health,
    output wire [`EMO_W-1:0]    emotion,
    output wire [`MENU_W-1:0]   menu_sel,
    output wire [`COLOR_W-1:0]  pet_color,
    output wire [`NAME_W-1:0]   name_chars,
    output wire [2:0]           name_cursor,     // 0..5 ตัวที่กำลังแก้ตอนตั้งชื่อ
    output wire [`ANIM_W-1:0]   anim_id,
    output wire                 dizzy_active,
    output wire                 critical_active,
    output wire [5:0]           countdown_sec,
    output wire [13:0]          age_days,
    output wire [1:0]           icu_round,       // 0..2 ข้อที่กำลังทำ
    // เสียง
    output wire                 sfx_start,
    output wire [`SFX_W-1:0]    sfx_id,
    output wire                 heartbeat_en,
    output wire                 warn_en
);
    // TODO (Karnsinee): เขียนจริงแทนบรรทัดข้างล่าง
    assign expr_gen_start  = 1'b0;
    assign fast_mode       = 1'b0;
    assign game_state      = `ST_TITLE;
    assign setup_phase     = `SETUP_NAME;
    assign hunger          = `STAT_INIT;
    assign happiness       = `STAT_INIT;
    assign health          = `STAT_INIT;
    assign emotion         = `EMO_HAPPY;
    assign menu_sel        = `MENU_FEED;
    assign pet_color       = `COLOR_PINK;
    assign name_chars      = {`NAME_W{1'b0}};
    assign name_cursor     = 3'd0;
    assign anim_id         = `ANIM_IDLE;
    assign dizzy_active    = 1'b0;
    assign critical_active = 1'b0;
    assign countdown_sec   = 6'd0;
    assign age_days        = 14'd0;
    assign icu_round       = 2'd0;
    assign sfx_start       = 1'b0;
    assign sfx_id          = `SFX_CLICK;
    assign heartbeat_en    = 1'b0;
    assign warn_en         = 1'b0;
endmodule

`default_nettype wire
