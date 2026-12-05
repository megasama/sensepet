// =============================================================================
// pwm_audio.v  —  เจ้าของ: Rinrada (M3)
// -----------------------------------------------------------------------------
// เล่นเสียงออกช่อง 3.5 mm ด้วยคลื่นสี่เหลี่ยม (square wave)
//   sfx_start (pulse) + sfx_id  -> เล่นเสียงสั้น 1 ครั้ง (เป็นโน้ตเรียงกันไม่เกิน 4 ตัว)
//                                  ถ้ามีเสียงใหม่มาระหว่างเล่น ให้ตัดไปเล่นเสียงใหม่
//   heartbeat_en (level)        -> วนเสียงหัวใจ "ตุบ-ตุบ ... " ตลอดที่ = 1 (ICU)
//   warn_en (level)             -> วนเสียงบี๊บเตือนทุก 1 วินาที ตลอดที่ = 1 (นับถอยหลัง)
//   ลำดับความสำคัญ: เสียงสั้น > heartbeat > warn
// aud_pwm_o = 1 คือ "ปล่อย", 0 คือ "ดึงลง" (top แปลงเป็น 'Z' / '0' ให้เอง)
// aud_sd    = 1 เปิดแอมป์
// ทำเสียง: ตัวนับนับถึงครึ่งคาบ (CLK_HZ / (2 x ความถี่)) แล้วกลับ output 1 ครั้ง
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module pwm_audio #(
    parameter integer CLK_HZ = `CLK_HZ      // testbench ลดค่านี้ได้ให้ sim เร็ว
) (
    input  wire              clk,
    input  wire              rst,
    input  wire              tick_1khz,
    input  wire              sfx_start,
    input  wire [`SFX_W-1:0] sfx_id,
    input  wire              heartbeat_en,
    input  wire              warn_en,
    output reg               aud_pwm_o,
    output wire              aud_sd
);
    // ครึ่งคาบของความถี่ f (หน่วย clock) ; f = 0 คือเงียบ
    function [23:0] half;
        input integer f;
        begin
            half = (f == 0) ? 24'd0 : CLK_HZ / (2 * f);
        end
    endfunction

    // ---- ตารางเสียงสั้น: คืนค่า {มีโน้ตไหม(1), ครึ่งคาบ(24), ยาวกี่ ms(10)}
    //      id = เสียงไหน, n = โน้ตตัวที่เท่าไหร่ (0..3)
    function [34:0] sfx_note;
        input [3:0] id;
        input [1:0] n;
        begin
            sfx_note = 35'd0;                                   // ไม่มีโน้ต = จบ
            case (id)
                `SFX_CLICK:   case (n) 0: sfx_note = {1'b1, half(1500), 10'd30};  default: ; endcase
                `SFX_EAT:     case (n) 0: sfx_note = {1'b1, half(523),  10'd80};
                                       1: sfx_note = {1'b1, half(659),  10'd80};
                                       2: sfx_note = {1'b1, half(784),  10'd120}; default: ; endcase
                `SFX_PLAY:    case (n) 0: sfx_note = {1'b1, half(784),  10'd80};
                                       1: sfx_note = {1'b1, half(1047), 10'd80};
                                       2: sfx_note = {1'b1, half(784),  10'd80};
                                       3: sfx_note = {1'b1, half(1047), 10'd120}; endcase
                `SFX_MED:     case (n) 0: sfx_note = {1'b1, half(659),  10'd150};
                                       1: sfx_note = {1'b1, half(523),  10'd150}; default: ; endcase
                `SFX_HAPPY:   case (n) 0: sfx_note = {1'b1, half(784),  10'd100};
                                       1: sfx_note = {1'b1, half(1047), 10'd150}; default: ; endcase
                `SFX_HUNGRY:  case (n) 0: sfx_note = {1'b1, half(440),  10'd150};
                                       1: sfx_note = {1'b1, half(0),    10'd80};
                                       2: sfx_note = {1'b1, half(440),  10'd150}; default: ; endcase
                `SFX_SICK:    case (n) 0: sfx_note = {1'b1, half(392),  10'd200};
                                       1: sfx_note = {1'b1, half(349),  10'd250}; default: ; endcase
                `SFX_DIZZY:   case (n) 0: sfx_note = {1'b1, half(1047), 10'd60};
                                       1: sfx_note = {1'b1, half(784),  10'd60};
                                       2: sfx_note = {1'b1, half(1047), 10'd60};
                                       3: sfx_note = {1'b1, half(784),  10'd60};  endcase
                `SFX_SLEEP:   case (n) 0: sfx_note = {1'b1, half(523),  10'd200};
                                       1: sfx_note = {1'b1, half(392),  10'd300}; default: ; endcase
                `SFX_CORRECT: case (n) 0: sfx_note = {1'b1, half(1047), 10'd80};
                                       1: sfx_note = {1'b1, half(1319), 10'd150}; default: ; endcase
                `SFX_WRONG:   case (n) 0: sfx_note = {1'b1, half(220),  10'd300}; default: ; endcase
                `SFX_SURVIVE: case (n) 0: sfx_note = {1'b1, half(523),  10'd100};
                                       1: sfx_note = {1'b1, half(659),  10'd100};
                                       2: sfx_note = {1'b1, half(784),  10'd100};
                                       3: sfx_note = {1'b1, half(1047), 10'd250}; endcase
                `SFX_DIE:     case (n) 0: sfx_note = {1'b1, half(784),  10'd200};
                                       1: sfx_note = {1'b1, half(659),  10'd200};
                                       2: sfx_note = {1'b1, half(523),  10'd400}; default: ; endcase
                default: ;
            endcase
        end
    endfunction

    // ---- ตารางเสียงวน: hb = 1 heartbeat, hb = 0 warn ; 4 ช่วงต่อรอบ
    function [33:0] loop_note;   // {ครึ่งคาบ(24), ยาวกี่ ms(10)}
        input       hb;
        input [1:0] n;
        begin
            if (hb)
                case (n)
                    0: loop_note = {half(110), 10'd80};    // ตุบ
                    1: loop_note = {half(0),   10'd120};
                    2: loop_note = {half(110), 10'd80};    // ตุบ
                    default: loop_note = {half(0), 10'd600};
                endcase
            else
                case (n)
                    0: loop_note = {half(1000), 10'd100};  // บี๊บ
                    default: loop_note = {half(0), 10'd300}; // เงียบ 3 x 300 = 900 ms
                endcase
        end
    endfunction

    // ---- 1) ตัวเล่นเสียงสั้น
    reg        sfx_active;
    reg [3:0]  sfx_cur;
    reg [1:0]  sfx_n;
    reg [9:0]  sfx_ms;
    wire [34:0] sfx_now  = sfx_note(sfx_cur, sfx_n);
    wire [34:0] sfx_next = sfx_note(sfx_cur, sfx_n + 2'd1);

    always @(posedge clk) begin
        if (rst) begin
            sfx_active <= 1'b0;
            sfx_cur    <= 4'd0;
            sfx_n      <= 2'd0;
            sfx_ms     <= 10'd0;
        end else if (sfx_start) begin                    // เสียงใหม่ตัดเสียงเก่าได้
            sfx_active <= 1'b1;
            sfx_cur    <= sfx_id;
            sfx_n      <= 2'd0;
            sfx_ms     <= 10'd0;
        end else if (sfx_active && tick_1khz) begin
            if (sfx_ms + 10'd1 >= sfx_now[9:0]) begin    // โน้ตนี้ครบเวลาแล้ว
                sfx_ms <= 10'd0;
                if (sfx_n == 2'd3 || !sfx_next[34])
                    sfx_active <= 1'b0;                  // หมดโน้ต = จบเสียง
                else
                    sfx_n <= sfx_n + 2'd1;
            end else begin
                sfx_ms <= sfx_ms + 10'd1;
            end
        end
    end

    // ---- 2) ตัวเล่นเสียงวน (heartbeat ก่อน warn)
    wire       loop_on = heartbeat_en || warn_en;
    reg        loop_hb;
    reg [1:0]  loop_n;
    reg [9:0]  loop_ms;
    wire [33:0] loop_now = loop_note(loop_hb, loop_n);

    always @(posedge clk) begin
        if (rst || !loop_on || (loop_hb != heartbeat_en)) begin
            loop_hb <= heartbeat_en;                     // เปลี่ยนแบบ -> เริ่มรอบใหม่
            loop_n  <= 2'd0;
            loop_ms <= 10'd0;
        end else if (tick_1khz) begin
            if (loop_ms + 10'd1 >= loop_now[9:0]) begin
                loop_ms <= 10'd0;
                loop_n  <= loop_n + 2'd1;                // 0..3 แล้ววนกลับเอง
            end else begin
                loop_ms <= loop_ms + 10'd1;
            end
        end
    end

    // ---- 3) เลือกว่าตอนนี้จะเล่นความถี่อะไร (เสียงสั้นชนะ)
    wire [23:0] half_sel = sfx_active ? sfx_now[33:10] :
                           loop_on    ? loop_now[33:10] : 24'd0;

    // ---- 4) ตัวสร้างคลื่นสี่เหลี่ยม
    reg [23:0] tone_cnt;
    reg [23:0] half_prev;
    always @(posedge clk) begin
        if (rst) begin
            tone_cnt  <= 24'd0;
            half_prev <= 24'd0;
            aud_pwm_o <= 1'b0;
        end else begin
            half_prev <= half_sel;
            if (half_sel == 24'd0) begin                 // เงียบ
                tone_cnt  <= 24'd0;
                aud_pwm_o <= 1'b0;
            end else if (half_sel != half_prev) begin    // เปลี่ยนโน้ต -> เริ่มนับใหม่
                tone_cnt  <= 24'd0;
            end else if (tone_cnt >= half_sel - 24'd1) begin
                tone_cnt  <= 24'd0;
                aud_pwm_o <= ~aud_pwm_o;                 // ครบครึ่งคาบ -> กลับขา
            end else begin
                tone_cnt  <= tone_cnt + 24'd1;
            end
        end
    end

    assign aud_sd = 1'b1;   // เปิดแอมป์ตลอด
endmodule

`default_nettype wire
