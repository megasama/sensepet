// =============================================================================
// tb_top_smoke.v  —  เช็คว่าทั้งโปรเจกต์ต่อสายครบและ compile ผ่าน  (โค้ดกลาง)
// -----------------------------------------------------------------------------
// รันทุกครั้งก่อน push เข้า main:  ./sim/run.sh sim/common/tb_top_smoke.v
// ถ้าขึ้น error = มีคนเปลี่ยนชื่อพอร์ต หรือพิมพ์ชื่อสัญญาณผิด
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_top_smoke;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = ~clk;

    reg  [15:0] sw = 16'h0000;
    reg  btnc = 0, btnu = 0, btnl = 0, btnr = 0, btnd = 0;
    wire [15:0] led;
    wire l16r, l16g, l16b, l17r, l17g, l17b;
    wire ca, cb, cc, cd, ce, cf, cg, dp;
    wire [7:0] an;
    wire [3:0] vr, vg, vb;
    wire hs, vs, aud_pwm, aud_sd;
    wire tmp_scl, tmp_sda;
    wire acl_sclk, acl_mosi, acl_csn;

    pullup(tmp_scl);
    pullup(tmp_sda);

    sensepet_top dut (
        .CLK100MHZ(clk), .CPU_RESETN(rst_n),
        .BTNC(btnc), .BTNU(btnu), .BTNL(btnl), .BTNR(btnr), .BTND(btnd),
        .SW(sw), .LED(led),
        .LED16_R(l16r), .LED16_G(l16g), .LED16_B(l16b),
        .LED17_R(l17r), .LED17_G(l17g), .LED17_B(l17b),
        .CA(ca), .CB(cb), .CC(cc), .CD(cd), .CE(ce), .CF(cf), .CG(cg), .DP(dp), .AN(an),
        .VGA_R(vr), .VGA_G(vg), .VGA_B(vb), .VGA_HS(hs), .VGA_VS(vs),
        .AUD_PWM(aud_pwm), .AUD_SD(aud_sd),
        .TMP_SCL(tmp_scl), .TMP_SDA(tmp_sda),
        .ACL_SCLK(acl_sclk), .ACL_MOSI(acl_mosi), .ACL_CSN(acl_csn), .ACL_MISO(1'b0)
    );

    initial begin
        repeat (10) @(posedge clk);
        rst_n = 1'b1;
        repeat (2000) @(posedge clk);
        $display("PASS: tb_top_smoke (top elaborated and ran 2000 cycles)");
        $finish;
    end
endmodule

`default_nettype wire
