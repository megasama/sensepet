// =============================================================================
// game_core.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// สมองของเกม: ต่อโมดูลย่อยเข้าด้วยกัน (ไม่มี logic เกมของตัวเอง นอกจาก clamp shake_amt)
//
//   game_fsm      : state หลัก, เมนู, ตั้งชื่อ/สี, sleep, animation, fast_mode, คำขอเสียง
//   stat_engine   : Hunger / Happiness / Health + age_days
//   icu_logic     : นับถอยหลังวิกฤต, รอบ ICU, ตรวจคำตอบจากสวิตช์
//   emotion_logic : เลือก emotion ตามลำดับ Sick > Dizzy > Hungry > Sleepy > Happy
//   sfx_ctrl      : รวมคำขอเสียงเป็น sfx_start/sfx_id ชุดเดียว (กันเสียงตัดกัน)
//
// Game Reset: game_rst เป็น wire ภายในไฟล์นี้เท่านั้น (ไม่ออกพอร์ต) -> sensor/VGA ทำงานต่อ
//   System Reset: sys_rst (CPU RESET) เข้าทุกโมดูลย่อยทาง rst
//
// [สัญญา] พอร์ตของ game_core ตรงกับ sensepet_top.v / Interface Spec ทุกตัว ห้ามเปลี่ยน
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
    // ---------------------------------------------------------------- สัญญาณภายใน
    wire game_rst;                                   // Game Reset (ภายในเท่านั้น)
    wire in_play  = (game_state == `ST_AWAKE) || (game_state == `ST_SLEEP);
    wire sleeping = (game_state == `ST_SLEEP);
    wire in_icu   = (game_state == `ST_ICU);
    wire hot      = (temp_level == `TEMP_HOT);

    // กัน shake_amt ผิดปกติ (เช่น 0 จาก accel_sensor ที่ยังเป็นโมดูลเปล่า / เกิน 20)
    wire [6:0] shake_amt_c = (shake_amt < `SHAKE_AMT_MIN) ? `SHAKE_AMT_MIN :
                             (shake_amt > `SHAKE_AMT_MAX) ? `SHAKE_AMT_MAX : shake_amt;

    wire cmd_feed, cmd_play, cmd_med, cmd_shake2, cmd_shake3;
    wire any_zero, any_crit, icu_trigger;
    wire ev_correct, ev_survive, ev_wrong;
    wire        hi_valid, lo_valid, lo_prio;
    wire [`SFX_W-1:0] hi_id, lo_id;

    // ---------------------------------------------------------------- FSM
    game_fsm u_fsm (
        .clk(clk), .rst(rst),
        .tick_10hz(tick_10hz), .tick_1hz(tick_1hz),
        .btn_pulse(btn_pulse), .btn_level(btn_level),
        .shake_event(shake_event), .shake_level(shake_level), .shake_amt(shake_amt_c),
        .hunger(hunger), .happiness(happiness), .emotion(emotion),
        .icu_trigger(icu_trigger),
        .ev_correct(ev_correct), .ev_survive(ev_survive), .ev_wrong(ev_wrong),
        .game_rst(game_rst), .fast_mode(fast_mode),
        .state(game_state), .setup_phase(setup_phase),
        .menu_sel(menu_sel), .pet_color(pet_color),
        .name_chars(name_chars), .name_cursor(name_cursor),
        .anim_id(anim_id), .dizzy_active(dizzy_active),
        .cmd_feed(cmd_feed), .cmd_play(cmd_play), .cmd_med(cmd_med),
        .cmd_shake2(cmd_shake2), .cmd_shake3(cmd_shake3),
        .hi_valid(hi_valid), .hi_id(hi_id),
        .lo_valid(lo_valid), .lo_id(lo_id), .lo_prio(lo_prio)
    );

    // ---------------------------------------------------------------- stat
    stat_engine u_stat (
        .clk(clk), .rst(rst), .game_rst(game_rst),
        .game_tick(game_tick), .run_en(in_play), .sleeping(sleeping), .hot(hot),
        .cmd_feed(cmd_feed), .cmd_play(cmd_play), .cmd_med(cmd_med),
        .cmd_shake2(cmd_shake2), .cmd_shake3(cmd_shake3),
        .cmd_revive(ev_survive),                     // ไม่ผ่าน register: revive พร้อมกับออกจาก ICU
        .shake_amt(shake_amt_c),
        .hunger(hunger), .happiness(happiness), .health(health),
        .age_days(age_days), .any_zero(any_zero), .any_crit(any_crit)
    );

    // ---------------------------------------------------------------- ICU
    icu_logic u_icu (
        .clk(clk), .rst(rst), .game_rst(game_rst),
        .tick_1hz(tick_1hz), .tick_10hz(tick_10hz),
        .in_play(in_play), .in_icu(in_icu),
        .any_zero(any_zero), .any_crit(any_crit),
        .btn_c_pulse(btn_pulse[`BTN_C]), .sw(sw),
        .expr_ready(expr_ready), .expr_nvars(expr_nvars),
        .expr_v0(expr_v0), .expr_v1(expr_v1), .expr_v2(expr_v2),
        .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target),
        .expr_gen_start(expr_gen_start),
        .critical_active(critical_active), .countdown_sec(countdown_sec),
        .icu_trigger(icu_trigger), .icu_round(icu_round),
        .ev_correct(ev_correct), .ev_survive(ev_survive), .ev_wrong(ev_wrong)
    );

    // ---------------------------------------------------------------- emotion
    emotion_logic #(.HOT_IS_SICK(1)) u_emo (
        .hunger(hunger), .health(health), .hot(hot),
        .dizzy_active(dizzy_active), .sleeping(sleeping),
        .emotion(emotion)
    );

    // ---------------------------------------------------------------- เสียง
    sfx_ctrl u_sfx (
        .clk(clk), .rst(rst), .tick_10hz(tick_10hz),
        .hi_valid(hi_valid), .hi_id(hi_id),
        .lo_valid(lo_valid), .lo_id(lo_id), .lo_prio(lo_prio),
        .sfx_start(sfx_start), .sfx_id(sfx_id)
    );

    assign heartbeat_en = in_icu;            // ICU: เสียงหัวใจ
    assign warn_en      = critical_active;   // นับถอยหลัง: บี๊บเตือน
endmodule

`default_nettype wire
