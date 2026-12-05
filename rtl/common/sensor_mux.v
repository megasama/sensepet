// =============================================================================
// sensor_mux.v  —  เลือกค่าจาก sensor จริง หรือ sensor ปลอมจากสวิตช์  (โค้ดกลาง)
// -----------------------------------------------------------------------------
// fake_en = 1 (SW15 ขึ้น และไม่ได้อยู่ใน ICU):
//   temp_level  = SW[14:13]   (0 Normal, 1 Warm, 2 Hot)
//   shake       = SW[12:11]   (0 ไม่เขย่า, 1..3 = Level) -> ส่ง shake_event ทุก 0.5 s
// ใช้ได้ 2 แบบ:
//   1) M1 ทดสอบเกมบนบอร์ดก่อนที่ sensor จริงจะเสร็จ
//   2) แผนสำรองวัน demo ถ้า sensor จริงมีปัญหา
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module sensor_mux (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 fake_en,
    input  wire [`TLVL_W-1:0]   fake_temp_level,
    input  wire [`SHAKE_W-1:0]  fake_shake_level,
    input  wire                 blink,              // 2 Hz จาก clock_tick_gen
    // ค่าจริง
    input  wire [`TLVL_W-1:0]   real_temp_level,
    input  wire                 real_shake_event,
    input  wire [`SHAKE_W-1:0]  real_shake_level,
    input  wire [6:0]           real_shake_amt,
    // ไปเข้าเกม
    output reg  [`TLVL_W-1:0]   temp_level,
    output reg                  shake_event,
    output reg  [`SHAKE_W-1:0]  shake_level,
    output reg  [6:0]           shake_amt
);
    reg blink_d;

    always @(posedge clk) begin
        if (rst) begin
            blink_d     <= 1'b0;
            temp_level  <= `TEMP_NORMAL;
            shake_event <= 1'b0;
            shake_level <= `SHAKE_NONE;
            shake_amt   <= 7'd0;
        end else begin
            blink_d <= blink;
            if (fake_en) begin
                temp_level  <= (fake_temp_level == 2'd3) ? `TEMP_HOT : fake_temp_level;
                shake_event <= (blink & ~blink_d) && (fake_shake_level != `SHAKE_NONE);
                shake_level <= fake_shake_level;
                shake_amt   <= 7'd10;
            end else begin
                temp_level  <= real_temp_level;
                shake_event <= real_shake_event;
                shake_level <= real_shake_level;
                shake_amt   <= real_shake_amt;
            end
        end
    end
endmodule

`default_nettype wire
