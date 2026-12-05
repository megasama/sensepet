// =============================================================================
// tb_btn_debounce.v  —  testbench ของ btn_debounce  (เจ้าของ: Rinrada M3)
// รัน:  ./sim/run.sh sim/m3_io/tb_btn_debounce.v
// ใน sim นี้ 1 ms = 10 cycle (ยิง tick_1khz ทุก 10 cycle)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_btn_debounce;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    // ---- tick_1khz ปลอม: สูง 1 cycle ทุก 10 cycle
    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 9) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 9);
    end

    reg  btn_raw = 1'b0;
    wire btn_level, btn_pulse;

    btn_debounce dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .btn_raw(btn_raw), .btn_level(btn_level), .btn_pulse(btn_pulse)
    );

    // ---- นับจำนวน pulse ที่ออกมา
    integer pulses = 0;
    always @(posedge clk) if (btn_pulse) pulses = pulses + 1;

    // ---- รอ n มิลลิวินาที (n x 10 cycle)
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
        $dumpfile("tb_btn_debounce.vcd");
        $dumpvars(0, tb_btn_debounce);

        repeat (5) @(posedge clk);
        rst = 1'b0;
        wait_ms(5);

        // ---- เคส 1: กดแบบเด้ง 5 รอบใน 5 ms แล้วกดค้าง 30 ms
        pulses = 0;
        for (i = 0; i < 5; i = i + 1) begin
            btn_raw = 1'b1; wait_ms(1);
            btn_raw = 1'b0; wait_ms(1);
        end
        btn_raw = 1'b1;
        wait_ms(30);
        check(btn_level == 1'b1, "case1: btn_level should be 1 after stable press");
        check(pulses == 1,       "case1: exactly 1 pulse for a bouncy press");

        // ---- เคส 2: กดค้างต่ออีก 50 ms ต้องไม่มี pulse เพิ่ม
        wait_ms(50);
        check(pulses == 1, "case2: holding the button must not add pulses");

        // ---- เคส 3: ปล่อยแบบเด้ง แล้วปล่อยนิ่ง 30 ms
        for (i = 0; i < 5; i = i + 1) begin
            btn_raw = 1'b0; wait_ms(1);
            btn_raw = 1'b1; wait_ms(1);
        end
        btn_raw = 1'b0;
        wait_ms(30);
        check(btn_level == 1'b0, "case3: btn_level should be 0 after release");
        check(pulses == 1,       "case3: releasing must not make a pulse");

        // ---- เคส 4: สัญญาณกระตุกสั้น 5 ms (ไม่ใช่การกดจริง) ต้องไม่นับ
        btn_raw = 1'b1; wait_ms(5);
        btn_raw = 1'b0; wait_ms(30);
        check(btn_level == 1'b0, "case4: 5 ms glitch must be ignored");
        check(pulses == 1,       "case4: 5 ms glitch must not make a pulse");

        // ---- เคส 5: กดครั้งที่สองแบบสะอาด ต้องได้ pulse ที่ 2
        btn_raw = 1'b1; wait_ms(30);
        check(pulses == 2, "case5: second press gives the 2nd pulse");

        if (errors == 0) $display("PASS: tb_btn_debounce");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
