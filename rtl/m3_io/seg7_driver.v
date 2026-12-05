// =============================================================================
// seg7_driver.v  —  เจ้าของ: Rinrada (M3)
// -----------------------------------------------------------------------------
// 8 หลัก: AN[7:0], หลัก 0 = ขวาสุด ; ทุกขา active-low (0 = ติด)
//   หลัก 3..0 (ขวา 4 หลัก):
//       critical_active = 1 -> countdown_sec เป็นเลขฐาน 10
//       ไม่งั้น              -> age_days เป็นเลขฐาน 10 (0..9999)
//       ไม่แสดงเลข 0 ข้างหน้า เช่น 30 แสดงเป็น "  30"
//       game_state = ST_TITLE -> ดับ
//   หลัก 7..4 (ซ้าย 4 หลัก): dbg_en = 1 -> dbg_value เป็นเลขฐาน 16, ไม่งั้นดับ
// สแกนทีละหลัก เปลี่ยนหลักทุก 1 ms (tick_1khz) -> ครบ 8 หลักทุก 8 ms
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module seg7_driver (
    input  wire              clk,
    input  wire              rst,
    input  wire              tick_1khz,
    input  wire [`ST_W-1:0]  game_state,
    input  wire              critical_active,
    input  wire [5:0]        countdown_sec,   // 0..63
    input  wire [13:0]       age_days,        // 0..9999
    input  wire              dbg_en,
    input  wire [15:0]       dbg_value,
    output reg  [6:0]        seg_n,           // {CG,CF,CE,CD,CC,CB,CA} active-low
    output wire              dp_n,
    output reg  [7:0]        an_n
);
    // ---- 1) ตัวนับว่าตอนนี้กำลังจุดหลักไหน (0..7)
    reg [2:0] digit;
    always @(posedge clk) begin
        if (rst)            digit <= 3'd0;
        else if (tick_1khz) digit <= digit + 3'd1;
    end

    // ---- 2) เลือกเลขที่จะโชว์ฝั่งขวา แล้วแปลงเป็น BCD
    wire [13:0] age_clamped = (age_days > 14'd9999) ? 14'd9999 : age_days;
    wire [13:0] num_right   = critical_active ? {8'd0, countdown_sec} : age_clamped;
    wire [15:0] bcd;

    bin2bcd u_bcd (.bin(num_right), .bcd(bcd));

    // ไม่แสดงเลข 0 ข้างหน้า (หลักหน่วยแสดงเสมอ)
    wire show3 = (bcd[15:12] != 4'd0);
    wire show2 = show3 || (bcd[11:8] != 4'd0);
    wire show1 = show2 || (bcd[7:4]  != 4'd0);
    wire right_on = (game_state != `ST_TITLE);

    // ---- 3) เลือกตัวเลข (nib) และเปิด/ดับ (on) ของหลักปัจจุบัน
    reg [3:0] nib;
    reg       on;
    always @(*) begin
        case (digit)
            3'd0: begin nib = bcd[3:0];          on = right_on;          end
            3'd1: begin nib = bcd[7:4];          on = right_on && show1; end
            3'd2: begin nib = bcd[11:8];         on = right_on && show2; end
            3'd3: begin nib = bcd[15:12];        on = right_on && show3; end
            3'd4: begin nib = dbg_value[3:0];    on = dbg_en;            end
            3'd5: begin nib = dbg_value[7:4];    on = dbg_en;            end
            3'd6: begin nib = dbg_value[11:8];   on = dbg_en;            end
            default: begin nib = dbg_value[15:12]; on = dbg_en;         end
        endcase
    end

    // ---- 4) ตารางรูปตัวเลข 0..F แบบ active-high {g,f,e,d,c,b,a}
    function [6:0] hex7;
        input [3:0] h;
        begin
            case (h)
                4'h0: hex7 = 7'b0111111;
                4'h1: hex7 = 7'b0000110;
                4'h2: hex7 = 7'b1011011;
                4'h3: hex7 = 7'b1001111;
                4'h4: hex7 = 7'b1100110;
                4'h5: hex7 = 7'b1101101;
                4'h6: hex7 = 7'b1111101;
                4'h7: hex7 = 7'b0000111;
                4'h8: hex7 = 7'b1111111;
                4'h9: hex7 = 7'b1101111;
                4'hA: hex7 = 7'b1110111;
                4'hB: hex7 = 7'b1111100;   // b ตัวเล็ก
                4'hC: hex7 = 7'b0111001;
                4'hD: hex7 = 7'b1011110;   // d ตัวเล็ก
                4'hE: hex7 = 7'b1111001;
                default: hex7 = 7'b1110001; // F
            endcase
        end
    endfunction

    // ---- 5) ส่งออกแบบมี register (กันไฟกะพริบเพี้ยน) และกลับเป็น active-low
    always @(posedge clk) begin
        if (rst) begin
            an_n  <= 8'hFF;
            seg_n <= 7'h7F;
        end else begin
            an_n  <= on ? ~(8'b0000_0001 << digit) : 8'hFF;
            seg_n <= ~hex7(nib);
        end
    end

    assign dp_n = 1'b1;   // ไม่ใช้จุด
endmodule

`default_nettype wire
