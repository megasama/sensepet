// =============================================================================
// sensepet_top.v  —  Top-level ของ SensePet  (โค้ดกลาง, ผู้ดูแล: Karnsinee M1)
// -----------------------------------------------------------------------------
// ไฟล์นี้แค่ "ต่อสาย" ไม่มี logic ของเกม
// ชื่อพอร์ตตรงกับ constraints/sensepet.xdc (ชื่อเดียวกับ Digilent master XDC)
// ถ้าต้องเพิ่มสายระหว่างโมดูล -> แจ้ง M1 แล้วแก้ Interface Spec ก่อน
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
`include "sensepet_config.vh"

module sensepet_top (
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
    input  wire        BTNC,
    input  wire        BTNU,
    input  wire        BTNL,
    input  wire        BTNR,
    input  wire        BTND,
    input  wire [15:0] SW,
    output wire [15:0] LED,
    output wire        LED16_R, LED16_G, LED16_B,
    output wire        LED17_R, LED17_G, LED17_B,
    output wire        CA, CB, CC, CD, CE, CF, CG, DP,
    output wire [7:0]  AN,
    output wire [3:0]  VGA_R,
    output wire [3:0]  VGA_G,
    output wire [3:0]  VGA_B,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire        AUD_PWM,
    output wire        AUD_SD,
    inout  wire        TMP_SCL,
    inout  wire        TMP_SDA,
    output wire        ACL_SCLK,
    output wire        ACL_MOSI,
    output wire        ACL_CSN,
    input  wire        ACL_MISO
);
    wire clk = CLK100MHZ;

    // ------------------------------------------------------------ reset + ticks
    wire sys_rst;
    wire pix_ce, tick_1khz, tick_10hz, tick_1hz, game_tick, blink;
    wire fast_mode;

    reset_sync u_reset (
        .clk(clk), .rst_n_async(CPU_RESETN), .rst(sys_rst)
    );

    clock_tick_gen #(.CLK_HZ(`CLK_HZ), .FAST_MULT(`FAST_MULT)) u_ticks (
        .clk(clk), .rst(sys_rst), .fast_mode(fast_mode),
        .pix_ce(pix_ce), .tick_1khz(tick_1khz), .tick_10hz(tick_10hz),
        .tick_1hz(tick_1hz), .game_tick(game_tick), .blink(blink)
    );

    // ------------------------------------------------------------ M3: buttons + switches
    wire [4:0]  btn_raw;
    wire [4:0]  btn_level, btn_pulse;
    wire [15:0] sw;

    assign btn_raw[`BTN_C] = BTNC;
    assign btn_raw[`BTN_U] = BTNU;
    assign btn_raw[`BTN_L] = BTNL;
    assign btn_raw[`BTN_R] = BTNR;
    assign btn_raw[`BTN_D] = BTND;

    input_conditioner u_inputs (
        .clk(clk), .rst(sys_rst), .tick_1khz(tick_1khz),
        .btn_raw(btn_raw), .sw_raw(SW),
        .btn_level(btn_level), .btn_pulse(btn_pulse), .sw(sw)
    );

    // ------------------------------------------------------------ M4: temperature (I2C)
    wire scl_drive_low, sda_drive_low;
    wire signed [`TEMP_W-1:0] temp_raw, temp_baseline;
    wire temp_valid, baseline_ready, i2c_error;
    wire [`TLVL_W-1:0] real_temp_level;

    assign TMP_SCL = scl_drive_low ? 1'b0 : 1'bz;   // open-drain
    assign TMP_SDA = sda_drive_low ? 1'b0 : 1'bz;

    temp_sensor u_temp (
        .clk(clk), .rst(sys_rst), .tick_1khz(tick_1khz),
        .scl_drive_low(scl_drive_low), .sda_drive_low(sda_drive_low), .sda_in(TMP_SDA),
        .temp_raw(temp_raw), .temp_valid(temp_valid),
        .temp_baseline(temp_baseline), .baseline_ready(baseline_ready),
        .temp_level(real_temp_level), .i2c_error(i2c_error)
    );

    // ------------------------------------------------------------ M5: accelerometer (SPI)
    wire signed [`ACC_W-1:0] accel_x, accel_y, accel_z;
    wire accel_valid, accel_ok;
    wire [`ACC_W-1:0]   shake_mag;
    wire                real_shake_event;
    wire [`SHAKE_W-1:0] real_shake_level;
    wire [6:0]          real_shake_amt;

    accel_sensor u_accel (
        .clk(clk), .rst(sys_rst), .tick_1khz(tick_1khz),
        .acl_sclk(ACL_SCLK), .acl_mosi(ACL_MOSI), .acl_csn(ACL_CSN), .acl_miso(ACL_MISO),
        .accel_x(accel_x), .accel_y(accel_y), .accel_z(accel_z),
        .accel_valid(accel_valid), .accel_ok(accel_ok),
        .shake_mag(shake_mag), .shake_event(real_shake_event),
        .shake_level(real_shake_level), .shake_amt(real_shake_amt)
    );

    // ------------------------------------------------------------ sensor ปลอม (SW15)
    wire [`ST_W-1:0]    game_state;
    wire                fake_en = sw[15] && (game_state != `ST_ICU);
    wire [`TLVL_W-1:0]  temp_level;
    wire                shake_event;
    wire [`SHAKE_W-1:0] shake_level;
    wire [6:0]          shake_amt;

    sensor_mux u_sensor_mux (
        .clk(clk), .rst(sys_rst), .fake_en(fake_en),
        .fake_temp_level(sw[14:13]), .fake_shake_level(sw[12:11]), .blink(blink),
        .real_temp_level(real_temp_level), .real_shake_event(real_shake_event),
        .real_shake_level(real_shake_level), .real_shake_amt(real_shake_amt),
        .temp_level(temp_level), .shake_event(shake_event),
        .shake_level(shake_level), .shake_amt(shake_amt)
    );

    // ------------------------------------------------------------ M5: ICU expression
    wire                expr_gen_start, expr_ready, expr_target;
    wire [1:0]          expr_nvars;
    wire [`VAR_W-1:0]   expr_v0, expr_v1, expr_v2;
    wire [`OP_W-1:0]    expr_op1, expr_op2;
    wire [15:0]         rnd;

`ifdef STUB_ICU_EXPR
    icu_expr_gen_stub u_expr (
`else
    icu_expr_gen u_expr (
`endif
        .clk(clk), .rst(sys_rst), .gen_start(expr_gen_start),
        .expr_ready(expr_ready), .expr_nvars(expr_nvars),
        .expr_v0(expr_v0), .expr_v1(expr_v1), .expr_v2(expr_v2),
        .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target),
        .rnd(rnd)
    );

    // ------------------------------------------------------------ M1: game core
    wire                setup_phase;
    wire [`STAT_W-1:0]  hunger, happiness, health;
    wire [`EMO_W-1:0]   emotion;
    wire [`MENU_W-1:0]  menu_sel;
    wire [`COLOR_W-1:0] pet_color;
    wire [`NAME_W-1:0]  name_chars;
    wire [2:0]          name_cursor;
    wire [`ANIM_W-1:0]  anim_id;
    wire                dizzy_active, critical_active;
    wire [5:0]          countdown_sec;
    wire [13:0]         age_days;
    wire [1:0]          icu_round;
    wire                sfx_start, heartbeat_en, warn_en;
    wire [`SFX_W-1:0]   sfx_id;

`ifdef STUB_GAME_CORE
    game_core_stub u_game (
`else
    game_core u_game (
`endif
        .clk(clk), .rst(sys_rst),
        .game_tick(game_tick), .tick_10hz(tick_10hz), .tick_1hz(tick_1hz),
        .btn_pulse(btn_pulse), .btn_level(btn_level), .sw(sw),
        .temp_level(temp_level), .shake_event(shake_event),
        .shake_level(shake_level), .shake_amt(shake_amt),
        .expr_ready(expr_ready), .expr_nvars(expr_nvars),
        .expr_v0(expr_v0), .expr_v1(expr_v1), .expr_v2(expr_v2),
        .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target),
        .expr_gen_start(expr_gen_start),
        .fast_mode(fast_mode),
        .game_state(game_state), .setup_phase(setup_phase),
        .hunger(hunger), .happiness(happiness), .health(health),
        .emotion(emotion), .menu_sel(menu_sel), .pet_color(pet_color),
        .name_chars(name_chars), .name_cursor(name_cursor),
        .anim_id(anim_id), .dizzy_active(dizzy_active),
        .critical_active(critical_active), .countdown_sec(countdown_sec),
        .age_days(age_days), .icu_round(icu_round),
        .sfx_start(sfx_start), .sfx_id(sfx_id),
        .heartbeat_en(heartbeat_en), .warn_en(warn_en)
    );

    // ------------------------------------------------------------ M2: video
    video_top u_video (
        .clk(clk), .rst(sys_rst), .pix_ce(pix_ce), .blink(blink),
        .game_state(game_state), .setup_phase(setup_phase),
        .hunger(hunger), .happiness(happiness), .health(health),
        .emotion(emotion), .menu_sel(menu_sel), .pet_color(pet_color),
        .name_chars(name_chars), .name_cursor(name_cursor),
        .anim_id(anim_id), .dizzy_active(dizzy_active), .temp_level(temp_level),
        .critical_active(critical_active), .countdown_sec(countdown_sec),
        .age_days(age_days), .icu_round(icu_round),
        .expr_nvars(expr_nvars), .expr_v0(expr_v0), .expr_v1(expr_v1), .expr_v2(expr_v2),
        .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target),
        .sw(sw),
        .vga_r(VGA_R), .vga_g(VGA_G), .vga_b(VGA_B), .vga_hs(VGA_HS), .vga_vs(VGA_VS)
    );

    // ------------------------------------------------------------ debug (SW[2:0] นอก ICU)
    wire [2:0] dbg_sel = sw[2:0];
    wire       dbg_en  = (game_state != `ST_ICU) && (dbg_sel != `DBG_OFF);
    reg [15:0] dbg_value;

    always @(*) begin
        case (dbg_sel)
            `DBG_TEMP_RAW:     dbg_value = {{3{temp_raw[`TEMP_W-1]}}, temp_raw};
            `DBG_TEMP_BASE:    dbg_value = {{3{temp_baseline[`TEMP_W-1]}}, temp_baseline};
            `DBG_SHAKE_MAG:    dbg_value = {4'h0, shake_mag};
            `DBG_ACCEL_X:      dbg_value = {{4{accel_x[`ACC_W-1]}}, accel_x};
            `DBG_HUNGER_HAPPY: dbg_value = {1'b0, hunger, 1'b0, happiness};
            `DBG_HEALTH_STATE: dbg_value = {1'b0, health, 5'b0, game_state};
            `DBG_STATUS:       dbg_value = {3'b0, i2c_error, 3'b0, accel_ok,
                                            3'b0, baseline_ready, 3'b0, fake_en};
            default:           dbg_value = 16'h0000;
        endcase
    end

    // ------------------------------------------------------------ M3: 7-segment
    wire [6:0] seg_n;
    seg7_driver u_seg7 (
        .clk(clk), .rst(sys_rst), .tick_1khz(tick_1khz),
        .game_state(game_state), .critical_active(critical_active),
        .countdown_sec(countdown_sec), .age_days(age_days),
        .dbg_en(dbg_en), .dbg_value(dbg_value),
        .seg_n(seg_n), .dp_n(DP), .an_n(AN)
    );
    assign {CG, CF, CE, CD, CC, CB, CA} = seg_n;

    // ------------------------------------------------------------ M3: audio
    wire aud_pwm_o;
    pwm_audio u_audio (
        .clk(clk), .rst(sys_rst), .tick_1khz(tick_1khz),
        .sfx_start(sfx_start), .sfx_id(sfx_id),
        .heartbeat_en(heartbeat_en), .warn_en(warn_en),
        .aud_pwm_o(aud_pwm_o), .aud_sd(AUD_SD)
    );
    assign AUD_PWM = aud_pwm_o ? 1'bz : 1'b0;   // Nexys A7: ขับ 0 หรือปล่อย Z เท่านั้น

    // ------------------------------------------------------------ M4: RGB LEDs
    wire [2:0] led16_rgb, led17_rgb;
    rgb_led_driver u_rgb (
        .clk(clk), .rst(sys_rst),
        .emotion(emotion), .game_state(game_state),
        .critical_active(critical_active), .blink(blink),
        .led16_rgb(led16_rgb), .led17_rgb(led17_rgb)
    );
    assign {LED16_R, LED16_G, LED16_B} = led16_rgb;
    assign {LED17_R, LED17_G, LED17_B} = led17_rgb;

    // ------------------------------------------------------------ LED[15:0]
    // ICU: LED = SW (ให้เห็นว่าเปิดสวิตช์ไหน) ; นอก ICU: ไฟสถานะ debug
    assign LED = (game_state == `ST_ICU) ? sw :
                 { fake_en, critical_active, emotion, game_state,
                   fast_mode, i2c_error, accel_ok, baseline_ready,
                   shake_level, temp_level };
endmodule

`default_nettype wire
