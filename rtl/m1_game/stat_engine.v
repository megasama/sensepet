// =============================================================================
// stat_engine.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// เก็บและคำนวณ Hunger / Happiness / Health (0..100) และอายุ (age_days)
//
// หลักการสำคัญ (กัน bug "ลดตามเวลา + feed พร้อมกันแล้วค่าหาย"):
//   - ทุกการเปลี่ยนแปลงในรอบ clock เดียวกัน (ลดตามเวลา, feed, play, shake, ...)
//     ถูกรวมเป็นส่วนเพิ่ม/ส่วนลดของแต่ละ stat แล้วผ่าน `SAT_ADD / `SAT_SUB ครั้งเดียว
//   - จึงไม่มี 95+20=115 หรือ 0-1=127 (กติกากลางข้อ 7)
//   - เพิ่ม/ลดจาก "pulse" หรือ "game_tick" เท่านั้น (ห้ามจาก level)
//
// กฎ (ค่าอยู่ใน sensepet_defs.vh ทั้งหมด หน่วยเป็น game_tick):
//   Hunger    -1 ทุก HUNGER_DECAY_TICKS (หลับ: SLEEP_HUNGER_TICKS)
//   Happiness -1 ทุก HAPPY_DECAY_TICKS  (หลับ: ไม่ลด)
//   Health    -1 ทุก HEALTH_DECAY_TICKS เมื่อ Hunger<20 หรือ Happiness<20
//   ร้อน(Hot) Happiness -1 ทุก HOT_HAPPY_TICKS (ไม่ลดตอนหลับ),
//             Health    -1 ทุก HOT_HEALTH_TICKS
//   หลับ      Health +1 ทุก SLEEP_HEAL_TICKS
//   คำสั่ง    feed/play/med (+20/+15/+25), shake L2 (+shake_amt Happiness),
//             shake L3 (Happiness -10, Health -5), revive (ค่าที่ <50 -> 50)
// ตัวนับเวลาทำงานเฉพาะตอน run_en (AWAKE/SLEEP) ; ใน TITLE/SETUP/ICU/DEAD ไม่ลดเวลา
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module stat_engine (
    input  wire                 clk,
    input  wire                 rst,           // sys_rst
    input  wire                 game_rst,      // Game Reset (pulse ภายใน game_core)
    input  wire                 game_tick,
    input  wire                 run_en,        // 1 = AWAKE หรือ SLEEP
    input  wire                 sleeping,      // 1 = SLEEP
    input  wire                 hot,           // temp_level == HOT
    // คำสั่ง (pulse 1 cycle)
    input  wire                 cmd_feed,
    input  wire                 cmd_play,
    input  wire                 cmd_med,
    input  wire                 cmd_shake2,    // Happiness += shake_amt
    input  wire                 cmd_shake3,    // Happiness -= 10, Health -= 5
    input  wire                 cmd_revive,    // stat ที่ < 50 -> ICU_REVIVE
    input  wire [6:0]           shake_amt,     // (clamp แล้วจาก game_core)
    // ค่า
    output reg  [`STAT_W-1:0]   hunger,
    output reg  [`STAT_W-1:0]   happiness,
    output reg  [`STAT_W-1:0]   health,
    output reg  [13:0]          age_days,
    output wire                 any_zero,      // stat ใดเป็น 0  -> เข้า ICU ทันที
    output wire                 any_crit       // stat ใดอยู่ 1..19 -> เริ่มนับถอยหลัง
);
    // ---------------------------------------------------------------- สถานะของ band
    assign any_zero = (hunger == 7'd0) || (happiness == 7'd0) || (health == 7'd0);
    assign any_crit = (`STAT_BAND(hunger)    == `BAND_CRITICAL) ||
                      (`STAT_BAND(happiness) == `BAND_CRITICAL) ||
                      (`STAT_BAND(health)    == `BAND_CRITICAL);

    // ---------------------------------------------------------------- ตัวนับของแต่ละอัตราลด
    reg [3:0] c_hun, c_hap, c_hlt, c_hot_hap, c_hot_hlt, c_heal;
    reg [5:0] c_age;

    wire gt = game_tick && run_en;

    wire [3:0] hun_thr = sleeping ? `SLEEP_HUNGER_TICKS : `HUNGER_DECAY_TICKS;

    wire hlt_cond     = (hunger < `TH_WARNING) || (happiness < `TH_WARNING);
    wire hap_cond     = !sleeping;
    wire hot_hap_cond = hot && !sleeping;     // หลับ = Happiness ไม่ลด (Proposal ข้อ 6)
    wire hot_hlt_cond = hot;
    wire heal_cond    = sleeping;

    wire hun_fire     = gt                 && ((c_hun + 5'd1)     >= hun_thr);
    wire hap_fire     = gt && hap_cond     && ((c_hap + 5'd1)     >= `HAPPY_DECAY_TICKS);
    wire hlt_fire     = gt && hlt_cond     && ((c_hlt + 5'd1)     >= `HEALTH_DECAY_TICKS);
    wire hot_hap_fire = gt && hot_hap_cond && ((c_hot_hap + 5'd1) >= `HOT_HAPPY_TICKS);
    wire hot_hlt_fire = gt && hot_hlt_cond && ((c_hot_hlt + 5'd1) >= `HOT_HEALTH_TICKS);
    wire heal_fire    = gt && heal_cond    && ((c_heal + 5'd1)    >= `SLEEP_HEAL_TICKS);

    // ---------------------------------------------------------------- รวมทุกเหตุการณ์ในรอบเดียวกัน
    // รวม "ส่วนที่เพิ่ม" (up) และ "ส่วนที่ลด" (dn) ของแต่ละ stat ก่อน แล้วค่อยผ่าน `SAT_ADD / `SAT_SUB
    // ครั้งเดียวต่อ stat (กติกากลางข้อ 7) -> ลดตามเวลา + feed พร้อมกันไม่หาย, ไม่ล้น 100, ไม่ต่ำกว่า 0
    wire [`STAT_W-1:0] up_hun = cmd_feed ? `FEED_AMT : 7'd0;
    wire [`STAT_W-1:0] dn_hun = hun_fire ? 7'd1      : 7'd0;

    wire [`STAT_W-1:0] up_hap = (cmd_play ? `PLAY_AMT : 7'd0) + (cmd_shake2 ? shake_amt : 7'd0);
    wire [`STAT_W-1:0] dn_hap = (hap_fire ? 7'd1 : 7'd0) + (hot_hap_fire ? 7'd1 : 7'd0)
                              + (cmd_shake3 ? `L3_HAPPY_LOSS : 7'd0);

    wire [`STAT_W-1:0] up_hlt = (heal_fire ? 7'd1 : 7'd0) + (cmd_med ? `MED_AMT : 7'd0);
    wire [`STAT_W-1:0] dn_hlt = (hlt_fire ? 7'd1 : 7'd0) + (hot_hlt_fire ? 7'd1 : 7'd0)
                              + (cmd_shake3 ? `L3_HEALTH_LOSS : 7'd0);

    wire [`STAT_W-1:0] hun_up = `SAT_ADD(hunger,    up_hun);
    wire [`STAT_W-1:0] hap_up = `SAT_ADD(happiness, up_hap);
    wire [`STAT_W-1:0] hlt_up = `SAT_ADD(health,     up_hlt);
    wire [`STAT_W-1:0] n_hun  = `SAT_SUB(hun_up, dn_hun);
    wire [`STAT_W-1:0] n_hap  = `SAT_SUB(hap_up, dn_hap);
    wire [`STAT_W-1:0] n_hlt  = `SAT_SUB(hlt_up, dn_hlt);

    // ---------------------------------------------------------------- register
    always @(posedge clk) begin
        if (rst || game_rst) begin
            hunger    <= `STAT_INIT;
            happiness <= `STAT_INIT;
            health    <= `STAT_INIT;
            age_days  <= 14'd0;
            c_hun     <= 4'd0;
            c_hap     <= 4'd0;
            c_hlt     <= 4'd0;
            c_hot_hap <= 4'd0;
            c_hot_hlt <= 4'd0;
            c_heal    <= 4'd0;
            c_age     <= 6'd0;
        end else begin
            // ---- stat (clamp 0..100 ครั้งเดียว) ; revive ทับท้ายสุด
            hunger    <= (cmd_revive && n_hun < `ICU_REVIVE) ? `ICU_REVIVE : n_hun;
            happiness <= (cmd_revive && n_hap < `ICU_REVIVE) ? `ICU_REVIVE : n_hap;
            health    <= (cmd_revive && n_hlt < `ICU_REVIVE) ? `ICU_REVIVE : n_hlt;

            // ---- ตัวนับอัตราลด (นับเฉพาะตอนเงื่อนไขจริง ; ไม่จริง = เคลียร์)
            if (gt) begin
                c_hun <= hun_fire ? 4'd0 : c_hun + 4'd1;

                if (!hap_cond)          c_hap <= 4'd0;
                else if (hap_fire)      c_hap <= 4'd0;
                else                    c_hap <= c_hap + 4'd1;

                if (!hlt_cond)          c_hlt <= 4'd0;
                else if (hlt_fire)      c_hlt <= 4'd0;
                else                    c_hlt <= c_hlt + 4'd1;

                if (!hot_hap_cond)      c_hot_hap <= 4'd0;
                else if (hot_hap_fire)  c_hot_hap <= 4'd0;
                else                    c_hot_hap <= c_hot_hap + 4'd1;

                if (!hot_hlt_cond)      c_hot_hlt <= 4'd0;
                else if (hot_hlt_fire)  c_hot_hlt <= 4'd0;
                else                    c_hot_hlt <= c_hot_hlt + 4'd1;

                if (!heal_cond)         c_heal <= 4'd0;
                else if (heal_fire)     c_heal <= 4'd0;
                else                    c_heal <= c_heal + 4'd1;

                // ---- อายุ: +1 วันทุก AGE_TICKS_PER_DAY game_tick (ไม่เกิน 9999)
                if (c_age + 6'd1 >= `AGE_TICKS_PER_DAY) begin
                    c_age <= 6'd0;
                    if (age_days < 14'd9999) age_days <= age_days + 14'd1;
                end else begin
                    c_age <= c_age + 6'd1;
                end
            end
        end
    end
endmodule

`default_nettype wire
