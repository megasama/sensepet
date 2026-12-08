// =============================================================================
// rgb_led_driver.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// LD16 = อารมณ์หลัก : Happy เขียว, Hungry เหลือง, Sick ม่วงแดง(magenta), Dizzy ฟ้า(cyan)
//                    ดับเมื่อ game_state = ST_SLEEP, ST_TITLE, ST_SETUP, ST_DEAD
//                    EMO_SLEEPY ไม่มีในตารางสี -> ดับ
// LD17 = สถานะพิเศษ (เรียงตามความสำคัญ):
//         ST_ICU           -> ขาว
//         critical_active  -> แดงกะพริบ (ใช้ blink)
//         ST_SLEEP         -> น้ำเงิน
//         อื่นๆ            -> ดับ
// ต้องหรี่ไฟด้วย PWM เพราะ RGB LED บนบอร์ดสว่างมาก (แยก duty ต่อสี R/G/B เพื่อให้สีผสมถูก)
// output active-high: 1 = ติด
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module rgb_led_driver #(
    // Per-channel brightness (on while the 8-bit counter < value, out of 256).
    // The green and blue dies on the Nexys A7 RGB LEDs are much brighter than
    // red, so equal duty makes white look blue and yellow look green.
    // Red gets more on-time to balance them. Tune on the board if needed.
    parameter [7:0] PWM_ON_R = 8'd64,  // 25.0 %
    parameter [7:0] PWM_ON_G = 8'd16,  //  6.3 %
    parameter [7:0] PWM_ON_B = 8'd24   //  9.4 %
)(
    input  wire              clk,
    input  wire              rst,
    input  wire [`EMO_W-1:0] emotion,
    input  wire [`ST_W-1:0]  game_state,
    input  wire              critical_active,
    input  wire              blink,
    output wire [2:0]        led16_rgb,   // {R,G,B}
    output wire [2:0]        led17_rgb    // {R,G,B}
);
    // colours {R,G,B}
    localparam [2:0] C_OFF     = 3'b000,
                     C_RED     = 3'b100,
                     C_GREEN   = 3'b010,
                     C_BLUE    = 3'b001,
                     C_YELLOW  = 3'b110,
                     C_MAGENTA = 3'b101,
                     C_CYAN    = 3'b011,
                     C_WHITE   = 3'b111;

    // ---- LD16: emotion colour (only while AWAKE or ICU)
    // (function + assign instead of always @(*): also evaluates at time 0 in sim)
    function [2:0] emo_to_color(input [`EMO_W-1:0] emo);
        case (emo)
            `EMO_HAPPY:  emo_to_color = C_GREEN;
            `EMO_HUNGRY: emo_to_color = C_YELLOW;
            `EMO_SICK:   emo_to_color = C_MAGENTA;
            `EMO_DIZZY:  emo_to_color = C_CYAN;
            default:     emo_to_color = C_OFF;   // EMO_SLEEPY: not in the colour table
        endcase
    endfunction

    wire [2:0] emo_color = emo_to_color(emotion);

    wire show_emotion = (game_state == `ST_AWAKE) || (game_state == `ST_ICU);
    wire game_on      = show_emotion || (game_state == `ST_SLEEP);

    wire [2:0] c16 = show_emotion ? emo_color : C_OFF;

    // ---- LD17: ICU white > critical blinking red > sleep blue > off
    wire [2:0] c17 = !game_on                     ? C_OFF :    // TITLE / SETUP / DEAD
                     (game_state == `ST_ICU)      ? C_WHITE :
                     critical_active              ? (blink ? C_RED : C_OFF) :
                     (game_state == `ST_SLEEP)    ? C_BLUE :
                                                    C_OFF;

    // ---- PWM dimming: free-running 8-bit counter
    reg [7:0] pwm_cnt;
    reg [2:0] led16_q, led17_q;
    // {R,G,B} enable for this PWM step
    wire [2:0] pwm_on = { pwm_cnt < PWM_ON_R, pwm_cnt < PWM_ON_G, pwm_cnt < PWM_ON_B };

    always @(posedge clk) begin
        if (rst) begin
            pwm_cnt <= 8'd0;
            led16_q <= C_OFF;
            led17_q <= C_OFF;
        end else begin
            pwm_cnt <= pwm_cnt + 8'd1;
            led16_q <= c16 & pwm_on;
            led17_q <= c17 & pwm_on;
        end
    end

    assign led16_rgb = led16_q;
    assign led17_rgb = led17_q;
endmodule

`default_nettype wire
