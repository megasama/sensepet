// =============================================================================
// btn_debounce.v  —  เจ้าของ: Rinrada (M3)
// ทำให้ปุ่ม 1 ปุ่มนิ่ง: sync 2 FF -> นิ่งครบ DEBOUNCE_MS ms -> btn_level
// btn_pulse = สูง 1 cycle ตอนเริ่มกด
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module btn_debounce (
    input  wire clk,
    input  wire rst,
    input  wire tick_1khz,   // สูง 1 cycle ทุก 1 ms
    input  wire btn_raw,     // ปุ่มจากบอร์ด (ยังเด้งอยู่)
    output reg  btn_level,   // 1 = กดค้างอยู่ (นิ่งแล้ว)
    output reg  btn_pulse    // 1 cycle ตอนเริ่มกด
);
    // ---- 1) sync 2 ชั้น
    reg sync0, sync1;
    always @(posedge clk) begin
        if (rst) begin
            sync0 <= 1'b0;
            sync1 <= 1'b0;
        end else begin
            sync0 <= btn_raw;
            sync1 <= sync0;
        end
    end

    // ---- 2) debounce + 3) pulse
    reg [4:0] cnt;           // นับได้ถึง 31 ms
    always @(posedge clk) begin
        if (rst) begin
            cnt       <= 5'd0;
            btn_level <= 1'b0;
            btn_pulse <= 1'b0;
        end else begin
            btn_pulse <= 1'b0;                 // ปกติเป็น 0
            if (sync1 == btn_level) begin
                cnt <= 5'd0;                   // ค่าไม่เปลี่ยน -> ไม่ต้องนับ
            end else if (tick_1khz) begin
                if (cnt == `DEBOUNCE_MS - 1) begin
                    cnt       <= 5'd0;
                    btn_level <= sync1;        // นิ่งครบแล้ว -> ยอมเปลี่ยน
                    if (sync1) btn_pulse <= 1'b1;  // เปลี่ยนเป็น "กด" -> ยิง pulse
                end else begin
                    cnt <= cnt + 5'd1;
                end
            end
        end
    end
endmodule

`default_nettype wire