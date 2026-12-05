// =============================================================================
// reset_sync.v  —  แปลงปุ่ม CPU_RESETN เป็น sys_rst  (โค้ดกลาง)
// -----------------------------------------------------------------------------
// กด CPU RESET -> rst เป็น 1 ทันที, ปล่อยปุ่ม -> rst กลับเป็น 0 ตรงกับขอบ clk
// หลังโหลด bitstream rst จะเป็น 1 อยู่ 3 cycle ก่อน (power-on reset)
// output rst = active-high ใช้แบบ synchronous ในทุกโมดูล
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module reset_sync (
    input  wire clk,
    input  wire rst_n_async,   // CPU_RESETN (active-low, ไม่ sync)
    output wire rst
);
    reg [2:0] sh = 3'b111;

    always @(posedge clk or negedge rst_n_async) begin
        if (!rst_n_async) sh <= 3'b111;
        else              sh <= {sh[1:0], 1'b0};
    end

    assign rst = sh[2];
endmodule

`default_nettype wire
