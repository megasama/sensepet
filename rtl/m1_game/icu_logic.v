// =============================================================================
// icu_logic.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// 1) นับถอยหลังวิกฤต (Critical)
//      critical_active = กำลังเล่น (AWAKE/SLEEP) และมี stat ใดอยู่ 1..19
//      นับ COUNTDOWN_SEC วินาทีจริง (tick_1hz — ไม่เร่งตาม BTNU)
//      ทุก stat กลับ >= 20 ก่อนนับถึง 0 -> หยุดและรีเซ็ตเป็น COUNTDOWN_SEC
//      icu_trigger = มี stat เป็น 0  หรือ  นับถึง 0   (FSM พาเข้า ICU ทันที ไม่ต้องตื่นก่อน)
// 2) มินิเกม ICU (ทำงานเมื่อ in_icu = 1)
//      เข้า ICU -> ส่ง expr_gen_start -> รอ expr_ready -> รอ BTNC -> เทียบคำตอบกับ expr_target
//      3 ข้อ (ICU_ROUNDS) ถูกหมด = ev_survive ; ผิดข้อเดียว = ev_wrong
//
// การคิดค่าโจทย์ (ตรงกับ Interface Spec และสิ่งที่ M2 วาดบนจอ):
//      n=1 : sw[v0]
//      n=2 : sw[v0] op1 sw[v1]
//      n=3 : (sw[v0] op1 sw[v1]) op2 sw[v2]
//   ใช้เฉพาะสวิตช์ที่ระบุในโจทย์ สวิตช์อื่นไม่มีผล
//
// ป้องกันค้าง: ถ้า icu_expr_gen ไม่ส่ง expr_ready ภายใน ICU_READY_TIMEOUT_TENTHS
//   (เช่น ตอน M5 ยังเป็นโมดูลเปล่า) จะถือว่าโจทย์พร้อมแล้วใช้ค่าที่ค้างอยู่ — เกมไม่ติดใน ICU
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module icu_logic #(
    parameter ICU_READY_TIMEOUT_TENTHS = 10        // 1.0 วินาที
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 game_rst,
    input  wire                 tick_1hz,
    input  wire                 tick_10hz,
    // สถานะจาก FSM / stat
    input  wire                 in_play,           // AWAKE หรือ SLEEP
    input  wire                 in_icu,            // state == ST_ICU
    input  wire                 any_zero,
    input  wire                 any_crit,
    // ผู้เล่น
    input  wire                 btn_c_pulse,
    input  wire [15:0]          sw,
    // โจทย์จาก icu_expr_gen
    input  wire                 expr_ready,
    input  wire [1:0]           expr_nvars,
    input  wire [`VAR_W-1:0]    expr_v0,
    input  wire [`VAR_W-1:0]    expr_v1,
    input  wire [`VAR_W-1:0]    expr_v2,
    input  wire [`OP_W-1:0]     expr_op1,
    input  wire [`OP_W-1:0]     expr_op2,
    input  wire                 expr_target,
    output reg                  expr_gen_start,
    // ผลลัพธ์
    output wire                 critical_active,
    output wire [5:0]           countdown_sec,
    output wire                 icu_trigger,       // level: ขอเข้า ICU
    output wire [1:0]           icu_round,
    output reg                  ev_correct,        // pulse: ตอบถูก 1 ข้อ
    output reg                  ev_survive,        // pulse: ถูกครบทุกข้อ
    output reg                  ev_wrong           // pulse: ตอบผิด -> ตาย
);
    // ---------------------------------------------------------------- 1) countdown
    reg [5:0] cd;
    wire crit_now = in_play && any_crit;

    assign critical_active = crit_now;
    assign countdown_sec   = cd;
    assign icu_trigger     = in_play && (any_zero || (any_crit && cd == 6'd0));

    always @(posedge clk) begin
        if (rst || game_rst)       cd <= `COUNTDOWN_SEC;
        else if (!crit_now)        cd <= `COUNTDOWN_SEC;       // ไม่วิกฤต = หยุดและรีเซ็ต
        else if (tick_1hz && cd != 6'd0) cd <= cd - 6'd1;
    end

    // ---------------------------------------------------------------- 2) ตรวจคำตอบ (combinational)
    wire a = sw[expr_v0];
    wire b = sw[expr_v1];
    wire c = sw[expr_v2];

    reg r1, r2;
    always @(*) begin
        case (expr_op1)
            `OP_AND: r1 = a & b;
            `OP_OR:  r1 = a | b;
            `OP_XOR: r1 = a ^ b;
            default: r1 = 1'b0;                 // op = 3 ห้ามใช้ตามสเปก
        endcase
        case (expr_op2)
            `OP_AND: r2 = r1 & c;
            `OP_OR:  r2 = r1 | c;
            `OP_XOR: r2 = r1 ^ c;
            default: r2 = 1'b0;
        endcase
    end

    wire expr_value = (expr_nvars == 2'd2) ? r1 :
                      (expr_nvars == 2'd3) ? r2 : a;     // 1 (และ 0 ที่ไม่ควรเกิด) = v0
    wire answer_ok  = (expr_value == expr_target);

    // ---------------------------------------------------------------- 3) ลำดับ ICU
    reg        icu_started;       // เริ่มลำดับ ICU แล้ว (ใช้แทนการตรวจขอบ in_icu ไม่พึ่ง wire combinational)
    reg        waiting;          // ส่ง gen_start แล้ว รอ expr_ready
    reg        ready_seen;       // โจทย์พร้อม รับ BTNC ได้
    reg [3:0]  to_cnt;
    reg [1:0]  round;
    assign icu_round = round;

    always @(posedge clk) begin
        if (rst || game_rst) begin
            icu_started    <= 1'b0;
            waiting        <= 1'b0;
            ready_seen     <= 1'b0;
            to_cnt         <= 4'd0;
            round          <= 2'd0;
            expr_gen_start <= 1'b0;
            ev_correct     <= 1'b0;
            ev_survive     <= 1'b0;
            ev_wrong       <= 1'b0;
        end else begin
            expr_gen_start <= 1'b0;
            ev_correct     <= 1'b0;
            ev_survive     <= 1'b0;
            ev_wrong       <= 1'b0;

            if (!in_icu) begin
                icu_started <= 1'b0;
                round      <= 2'd0;
                waiting    <= 1'b0;
                ready_seen <= 1'b0;
                to_cnt     <= 4'd0;
            end else if (!icu_started) begin
                icu_started    <= 1'b1;
                round          <= 2'd0;
                waiting        <= 1'b1;
                ready_seen     <= 1'b0;
                to_cnt         <= 4'd0;
                expr_gen_start <= 1'b1;
            end else if (waiting) begin
                if (expr_ready) begin
                    waiting    <= 1'b0;
                    ready_seen <= 1'b1;
                end else if (tick_10hz) begin
                    if (to_cnt >= ICU_READY_TIMEOUT_TENTHS - 1) begin
                        waiting    <= 1'b0;         // timeout: ใช้ค่าที่ค้างอยู่
                        ready_seen <= 1'b1;
                    end else begin
                        to_cnt <= to_cnt + 4'd1;
                    end
                end
            end else if (ready_seen && btn_c_pulse) begin
                if (answer_ok) begin
                    ev_correct <= 1'b1;
                    if (round == `ICU_ROUNDS - 1) begin
                        ev_survive <= 1'b1;
                    end else begin
                        round          <= round + 2'd1;
                        ready_seen     <= 1'b0;
                        waiting        <= 1'b1;
                        to_cnt         <= 4'd0;
                        expr_gen_start <= 1'b1;
                    end
                end else begin
                    ev_wrong <= 1'b1;
                end
            end
        end
    end
endmodule

`default_nettype wire
