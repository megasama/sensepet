// =============================================================================
// tb_lfsr16.v  —  เจ้าของ: Warattaya (M5)
// ทดสอบ lfsr16:
//   1) หลัง reset ได้ค่า seed (ไม่ใช่ 0)
//   2) เดิน 65535 cycle ต้องไม่เจอ 0 เลย
//   3) ต้องไม่กลับมาที่ seed ก่อนครบ 65535 cycle และกลับมาพอดีที่ cycle ที่ 65535
//      (= maximal length, ได้ครบทุกค่า 1..65535)
// รัน: ./sim/run.sh sim/m5_accel_rand/tb_lfsr16.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_lfsr16;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    wire [15:0] q;
    lfsr16 #(.SEED(16'hACE1)) dut (.clk(clk), .rst(rst), .q(q));

    integer errors = 0;
    integer i;
    integer first_repeat = -1;   // cycle แรกที่กลับมาเป็น seed
    reg [15:0] seed_val;

    initial begin
        $dumpfile("tb_lfsr16.vcd");
        $dumpvars(0, tb_lfsr16);

        repeat (3) @(posedge clk);
        #1;
        seed_val = q;
        if (seed_val == 16'h0000) begin
            errors = errors + 1;
            $display("FAIL: ค่าหลัง reset เป็น 0");
        end
        rst = 1'b0;

        for (i = 1; i <= 65535; i = i + 1) begin
            @(posedge clk); #1;
            if (q == 16'h0000) begin
                errors = errors + 1;
                $display("FAIL: LFSR เป็น 0 ที่ cycle %0d", i);
            end
            if (q == seed_val && first_repeat < 0) first_repeat = i;
        end

        if (first_repeat != 65535) begin
            errors = errors + 1;
            $display("FAIL: วนกลับ seed ที่ cycle %0d (ต้องเป็น 65535)", first_repeat);
        end

        if (errors == 0) $display("PASS: tb_lfsr16 (period = 65535, never 0)");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
