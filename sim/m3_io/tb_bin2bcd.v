// =============================================================================
// tb_bin2bcd.v  —  testbench ของ bin2bcd  (เจ้าของ: Rinrada M3)
// รัน:  ./sim/run.sh sim/m3_io/tb_bin2bcd.v
// เทสครบทุกค่า 0..9999 เทียบกับคำตอบที่คิดด้วย / และ %
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_bin2bcd;
    reg  [13:0] bin;
    wire [15:0] bcd;

    bin2bcd dut (.bin(bin), .bcd(bcd));

    integer n, errors;
    reg [15:0] expected;

    initial begin
        errors = 0;
        for (n = 0; n <= 9999; n = n + 1) begin
            bin = n;
            #1;
            expected[15:12] = n / 1000;
            expected[11:8]  = (n / 100) % 10;
            expected[7:4]   = (n / 10) % 10;
            expected[3:0]   = n % 10;
            if (bcd !== expected) begin
                errors = errors + 1;
                if (errors <= 10)
                    $display("FAIL: bin=%0d  got %h  expected %h", n, bcd, expected);
            end
        end
        // ตัวอย่างให้เห็นด้วยตา
        bin = 1234; #1; $display("1234 -> %h", bcd);
        bin = 9999; #1; $display("9999 -> %h", bcd);

        if (errors == 0) $display("PASS: tb_bin2bcd (checked 0..9999)");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
