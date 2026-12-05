// =============================================================================
// game_core_stub.v  —  game_core ปลอม (โค้ดกลาง)  ใช้ทดสอบก่อนที่ M1 จะเสร็จ
// -----------------------------------------------------------------------------
// เปิดใช้: เอา // ออกหน้า `define STUB_GAME_CORE ใน sensepet_config.vh
// พอร์ตเหมือน game_core ทุกตัว ; คุมด้วยสวิตช์ (ไม่ต้องใช้ปุ่ม):
//   SW[2:0]   game_state   (0 TITLE,1 SETUP,2 AWAKE,3 SLEEP,4 ICU,5 DEAD)
//   SW[5:3]   emotion      (0 Happy,1 Hungry,2 Sick,3 Dizzy,4 Sleepy)
//   SW[7:6]   pet_color
//   SW[10:8]  anim_id
//   SW[11]    critical_active (countdown 30 -> 0 วนไป)
//   SW[12]    setup_phase
//   SW[13]    เล่น sfx ไล่ทีละเสียงทุก 2 วินาที
//   SW[14]    heartbeat_en
//   SW[15]    warn_en
// ค่า stat 3 ตัววิ่งขึ้นลง 0..100 เอง, menu_sel เลื่อนทุก 1 วินาที,
// age_days +1 ทุก 1 วินาที, ชื่อ = "MOCHI"
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module game_core_stub (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 game_tick,
    input  wire                 tick_10hz,
    input  wire                 tick_1hz,
    input  wire [4:0]           btn_pulse,
    input  wire [4:0]           btn_level,
    input  wire [15:0]          sw,
    input  wire [`TLVL_W-1:0]   temp_level,
    input  wire                 shake_event,
    input  wire [`SHAKE_W-1:0]  shake_level,
    input  wire [6:0]           shake_amt,
    input  wire                 expr_ready,
    input  wire [1:0]           expr_nvars,
    input  wire [`VAR_W-1:0]    expr_v0,
    input  wire [`VAR_W-1:0]    expr_v1,
    input  wire [`VAR_W-1:0]    expr_v2,
    input  wire [`OP_W-1:0]     expr_op1,
    input  wire [`OP_W-1:0]     expr_op2,
    input  wire                 expr_target,
    output wire                 expr_gen_start,
    output wire                 fast_mode,
    output wire [`ST_W-1:0]     game_state,
    output wire                 setup_phase,
    output reg  [`STAT_W-1:0]   hunger,
    output reg  [`STAT_W-1:0]   happiness,
    output reg  [`STAT_W-1:0]   health,
    output wire [`EMO_W-1:0]    emotion,
    output reg  [`MENU_W-1:0]   menu_sel,
    output wire [`COLOR_W-1:0]  pet_color,
    output wire [`NAME_W-1:0]   name_chars,
    output reg  [2:0]           name_cursor,
    output wire [`ANIM_W-1:0]   anim_id,
    output wire                 dizzy_active,
    output wire                 critical_active,
    output reg  [5:0]           countdown_sec,
    output reg  [13:0]          age_days,
    output reg  [1:0]           icu_round,
    output reg                  sfx_start,
    output reg  [`SFX_W-1:0]    sfx_id,
    output wire                 heartbeat_en,
    output wire                 warn_en
);
    reg [2:0] sec_cnt;
    reg       dir_h, dir_p, dir_l;

    assign expr_gen_start  = 1'b0;
    assign fast_mode       = 1'b0;
    assign game_state      = (sw[2:0] > `ST_DEAD) ? `ST_DEAD : sw[2:0];
    assign emotion         = (sw[5:3] > `EMO_SLEEPY) ? `EMO_SLEEPY : sw[5:3];
    assign pet_color       = sw[7:6];
    assign anim_id         = sw[10:8];
    assign critical_active = sw[11];
    assign setup_phase     = sw[12];
    assign heartbeat_en    = sw[14];
    assign warn_en         = sw[15];
    assign dizzy_active    = (emotion == `EMO_DIZZY);
    // "MOCHI " : M=13 O=15 C=3 H=8 I=9 space=0  (ตัวที่ 0 อยู่บิตล่าง)
    assign name_chars      = {5'd0, 5'd9, 5'd8, 5'd3, 5'd15, 5'd13};

    always @(posedge clk) begin
        if (rst) begin
            hunger        <= 7'd90;
            happiness     <= 7'd50;
            health        <= 7'd10;
            dir_h         <= 1'b0;
            dir_p         <= 1'b1;
            dir_l         <= 1'b1;
            menu_sel      <= `MENU_FEED;
            name_cursor   <= 3'd0;
            countdown_sec <= `COUNTDOWN_SEC;
            age_days      <= 14'd0;
            icu_round     <= 2'd0;
            sec_cnt       <= 3'd0;
            sfx_start     <= 1'b0;
            sfx_id        <= `SFX_CLICK;
        end else begin
            sfx_start <= 1'b0;

            // stat วิ่งขึ้นลงช้าๆ (ทุก 100 ms ขยับ 1)
            if (tick_10hz) begin
                if (dir_h) begin if (hunger    >= 7'd100) dir_h <= 1'b0; else hunger    <= hunger + 7'd1; end
                else       begin if (hunger    == 7'd0)   dir_h <= 1'b1; else hunger    <= hunger - 7'd1; end
                if (dir_p) begin if (happiness >= 7'd100) dir_p <= 1'b0; else happiness <= happiness + 7'd1; end
                else       begin if (happiness == 7'd0)   dir_p <= 1'b1; else happiness <= happiness - 7'd1; end
                if (dir_l) begin if (health    >= 7'd100) dir_l <= 1'b0; else health    <= health + 7'd1; end
                else       begin if (health    == 7'd0)   dir_l <= 1'b1; else health    <= health - 7'd1; end
            end

            if (tick_1hz) begin
                menu_sel      <= (menu_sel == `MENU_COUNT - 1) ? `MENU_FEED : menu_sel + 3'd1;
                name_cursor   <= (name_cursor == `NAME_LEN - 1) ? 3'd0 : name_cursor + 3'd1;
                age_days      <= (age_days == 14'd9999) ? 14'd0 : age_days + 14'd1;
                icu_round     <= (icu_round == `ICU_ROUNDS - 1) ? 2'd0 : icu_round + 2'd1;
                countdown_sec <= (countdown_sec == 6'd0) ? `COUNTDOWN_SEC : countdown_sec - 6'd1;
                sec_cnt       <= sec_cnt + 3'd1;
                if (sw[13] && sec_cnt[0]) begin
                    sfx_start <= 1'b1;
                    sfx_id    <= (sfx_id == `SFX_DIE) ? `SFX_CLICK : sfx_id + 4'd1;
                end
            end
        end
    end
endmodule

`default_nettype wire
