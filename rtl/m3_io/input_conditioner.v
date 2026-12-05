// =============================================================================
// input_conditioner.v  —  เจ้าของ: Rinrada (M3)
// -----------------------------------------------------------------------------
// รับปุ่ม 5 ปุ่ม + สวิตช์ 16 ตัวจากบอร์ด ทำให้ปลอดภัยก่อนส่งให้คนอื่น
//   - ปุ่ม: ใช้ btn_debounce 5 ตัว (1 ตัวต่อ 1 ปุ่ม)
//   - สวิตช์: sync 2 FF อย่างเดียว (สวิตช์เลื่อนไม่ต้อง debounce)
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ตของโมดูลนี้ (top ใช้อยู่)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module input_conditioner (
    input  wire        clk,
    input  wire        rst,
    input  wire        tick_1khz,
    input  wire [4:0]  btn_raw,     // index ตาม `BTN_C `BTN_U `BTN_L `BTN_R `BTN_D
    input  wire [15:0] sw_raw,
    output wire [4:0]  btn_level,   // 1 = กดค้างอยู่ (debounce แล้ว)
    output wire [4:0]  btn_pulse,   // 1 cycle ตอนเริ่มกด
    output wire [15:0] sw           // sync แล้ว
);
    // ---- ปุ่ม: สร้าง btn_debounce 5 ตัวด้วย generate (ปุ่มที่ i ใช้บิตที่ i)
    genvar i;
    generate
        for (i = 0; i < 5; i = i + 1) begin : g_btn
            btn_debounce u_db (
                .clk       (clk),
                .rst       (rst),
                .tick_1khz (tick_1khz),
                .btn_raw   (btn_raw[i]),
                .btn_level (btn_level[i]),
                .btn_pulse (btn_pulse[i])
            );
        end
    endgenerate

    // ---- สวิตช์: sync 2 ชั้น
    reg [15:0] sw_s0, sw_s1;
    always @(posedge clk) begin
        if (rst) begin
            sw_s0 <= 16'h0000;
            sw_s1 <= 16'h0000;
        end else begin
            sw_s0 <= sw_raw;
            sw_s1 <= sw_s0;
        end
    end
    assign sw = sw_s1;
endmodule

`default_nettype wire
