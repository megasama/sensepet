// =============================================================================
// tb_input_conditioner.v  —  testbench ของ input_conditioner  (เจ้าของ: Rinrada M3)
// รัน:  ./sim/run.sh sim/m3_io/tb_input_conditioner.v
// ใน sim นี้ 1 ms = 10 cycle
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_input_conditioner;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 9) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 9);
    end

    reg  [4:0]  btn_raw = 5'b0;
    reg  [15:0] sw_raw  = 16'h0000;
    wire [4:0]  btn_level, btn_pulse;
    wire [15:0] sw;

    input_conditioner dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .btn_raw(btn_raw), .sw_raw(sw_raw),
        .btn_level(btn_level), .btn_pulse(btn_pulse), .sw(sw)
    );

    // ---- นับ pulse แยกทีละปุ่ม
    integer pc [0:4];
    integer k;
    initial for (k = 0; k < 5; k = k + 1) pc[k] = 0;
    always @(posedge clk)
        for (k = 0; k < 5; k = k + 1)
            if (btn_pulse[k]) pc[k] = pc[k] + 1;

    task wait_ms(input integer n);
        begin
            repeat (n * 10) @(posedge clk);
        end
    endtask

    integer errors = 0;
    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s  (t=%0t)", msg, $time);
            end
        end
    endtask

    integer i;
    initial begin
        $dumpfile("tb_input_conditioner.vcd");
        $dumpvars(0, tb_input_conditioner);

        repeat (5) @(posedge clk);
        rst = 1'b0;
        wait_ms(5);

        // ---- เคส 1: กด BTNL แบบเด้ง -> pulse เฉพาะบิต BTN_L 1 ครั้ง ปุ่มอื่นไม่มี
        for (i = 0; i < 4; i = i + 1) begin
            btn_raw[`BTN_L] = 1'b1; wait_ms(1);
            btn_raw[`BTN_L] = 1'b0; wait_ms(1);
        end
        btn_raw[`BTN_L] = 1'b1; wait_ms(30);
        check(pc[`BTN_L] == 1,             "case1: BTNL gives 1 pulse");
        check(btn_level[`BTN_L] == 1'b1,   "case1: BTNL level is 1");
        check(pc[`BTN_C] + pc[`BTN_U] + pc[`BTN_R] + pc[`BTN_D] == 0,
              "case1: other buttons must stay quiet");
        btn_raw[`BTN_L] = 1'b0; wait_ms(30);

        // ---- เคส 2: กด BTNC กับ BTNR พร้อมกัน -> ได้คนละ 1 pulse
        btn_raw[`BTN_C] = 1'b1;
        btn_raw[`BTN_R] = 1'b1;
        wait_ms(30);
        check(pc[`BTN_C] == 1 && pc[`BTN_R] == 1, "case2: BTNC and BTNR 1 pulse each");
        btn_raw = 5'b0; wait_ms(30);

        // ---- เคส 3: BTNU ค้าง (ใช้เร่งเวลา) -> level ค้าง 1 ตลอด
        btn_raw[`BTN_U] = 1'b1; wait_ms(100);
        check(btn_level[`BTN_U] == 1'b1, "case3: BTNU level stays 1 while held");
        check(pc[`BTN_U] == 1,           "case3: BTNU held = only 1 pulse");
        btn_raw = 5'b0; wait_ms(30);

        // ---- เคส 4: สวิตช์ผ่านไปได้ ช้า 2 cycle
        sw_raw = 16'hA5C3;
        repeat (3) @(posedge clk);
        check(sw == 16'hA5C3, "case4: sw follows sw_raw after sync");

        if (errors == 0) $display("PASS: tb_input_conditioner");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
