// =============================================================================
// tb_template.v  —  แม่แบบ testbench  (copy ไปไว้ในโฟลเดอร์ sim/ ของตัวเองแล้วแก้)
// -----------------------------------------------------------------------------
// 1) เปลี่ยนชื่อไฟล์และชื่อ module เป็น tb_<ชื่อโมดูล> (ชื่อไฟล์ = ชื่อ module)
// 2) ประกาศ reg สำหรับ input, wire สำหรับ output ของ DUT
// 3) เขียนเคสทดสอบใน initial ด้วย task check(...) ให้ได้ PASS/FAIL เอง
// 4) รัน:  ./sim/run.sh sim/<โฟลเดอร์>/tb_<ชื่อโมดูล>.v
//    ดูคลื่น: gtkwave build/tb_<ชื่อโมดูล>.vcd   (ไฟล์อยู่ใน build/)   (หรือรันใน Vivado Simulation)
// เคล็ดลับ: tick ต่างๆ สร้างเองใน tb ได้เลย ไม่ต้องรอเวลาจริง
//           เช่น ยิง tick_1khz ทุก 10 cycle แทน 100,000 cycle
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_template;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    // ---- tick ปลอมสำหรับ sim (สูง 1 cycle ทุก 10 cycle)
    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 9) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 9);
    end

    // ---- DUT: แทนที่ด้วยโมดูลของตัวเอง
    // my_module dut ( .clk(clk), .rst(rst), ... );

    integer errors = 0;
    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s  (t=%0t)", msg, $time);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_template.vcd");
        $dumpvars(0, tb_template);

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // ---- เคสที่ 1: ...
        // input = ...; repeat (N) @(posedge clk);
        // check(output == ค่าที่คาด, "อธิบายเคส");

        if (errors == 0) $display("PASS: tb_template");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
