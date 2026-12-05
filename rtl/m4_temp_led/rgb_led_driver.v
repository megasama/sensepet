// =============================================================================
// rgb_led_driver.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// LD16 = อารมณ์หลัก : Happy เขียว, Hungry เหลือง, Sick ม่วงแดง(magenta), Dizzy ฟ้า(cyan)
//                    ดับเมื่อ game_state = ST_SLEEP, ST_TITLE, ST_SETUP, ST_DEAD
// LD17 = สถานะพิเศษ (เรียงตามความสำคัญ):
//         ST_ICU           -> ขาว
//         critical_active  -> แดงกะพริบ (ใช้ blink)
//         ST_SLEEP         -> น้ำเงิน
//         อื่นๆ            -> ดับ
// ต้องหรี่ไฟด้วย PWM (duty ~10-20%) เพราะ RGB LED บนบอร์ดสว่างมาก
// output active-high: 1 = ติด
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module rgb_led_driver (
    input  wire              clk,
    input  wire              rst,
    input  wire [`EMO_W-1:0] emotion,
    input  wire [`ST_W-1:0]  game_state,
    input  wire              critical_active,
    input  wire              blink,
    output wire [2:0]        led16_rgb,   // {R,G,B}
    output wire [2:0]        led17_rgb    // {R,G,B}
);
    // TODO (Varakron): เขียนจริงแทนบรรทัดข้างล่าง
    assign led16_rgb = 3'b000;
    assign led17_rgb = 3'b000;
endmodule

`default_nettype wire
