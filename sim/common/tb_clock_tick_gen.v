// =============================================================================
// tb_clock_tick_gen.v  —  ตัวอย่าง testbench แบบตรวจเอง (self-checking)  (โค้ดกลาง)
// -----------------------------------------------------------------------------
// ใช้เป็นแบบอย่างเขียน testbench ของตัวเอง: สร้าง clock, reset, รอ, ตรวจ, สรุป PASS/FAIL
// รัน:  ./sim/run.sh sim/common/tb_clock_tick_gen.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_clock_tick_gen;
    // ลด CLK_HZ ให้ sim เร็ว: 10_000 Hz -> tick_1khz ทุก 10 cycle, tick_1hz ทุก 10_000 cycle
    localparam integer CLK_HZ = 10_000;

    reg  clk = 1'b0;
    reg  rst = 1'b1;
    reg  fast_mode = 1'b0;
    wire pix_ce, tick_1khz, tick_10hz, tick_1hz, game_tick, blink;

    clock_tick_gen #(.CLK_HZ(CLK_HZ), .FAST_MULT(20)) dut (
        .clk(clk), .rst(rst), .fast_mode(fast_mode),
        .pix_ce(pix_ce), .tick_1khz(tick_1khz), .tick_10hz(tick_10hz),
        .tick_1hz(tick_1hz), .game_tick(game_tick), .blink(blink)
    );

    always #5 clk = ~clk;   // 100 MHz (คาบ 10 ns) — ตัวเลขเวลาใน sim ไม่สำคัญ นับเป็น cycle

    integer errors = 0;
    integer n_pix = 0, n_1hz = 0, n_game = 0;

    always @(posedge clk) begin
        if (pix_ce)    n_pix  = n_pix + 1;
        if (tick_1hz)  n_1hz  = n_1hz + 1;
        if (game_tick) n_game = n_game + 1;
    end

    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s  (t=%0t)", msg, $time);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_clock_tick_gen.vcd");
        $dumpvars(0, tb_clock_tick_gen);

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // ---- 3 วินาทีจำลอง (3 * CLK_HZ cycle) แบบปกติ
        n_pix = 0; n_1hz = 0; n_game = 0;
        repeat (3 * CLK_HZ + 20) @(posedge clk);   // +20 เผื่อ tick แรกช้ากว่า 1 วินาทีไม่กี่ cycle
        check(n_1hz == 3,               "tick_1hz should fire 3 times in 3 s");
        check(n_game == 3,              "game_tick = 1 Hz when fast_mode=0");
        check(n_pix == (3 * CLK_HZ + 20) / 4, "pix_ce every 4 cycles");

        // ---- 1 วินาทีจำลองแบบเร่งเวลา -> game_tick ~20 ครั้ง
        fast_mode = 1'b1;
        n_game = 0;
        repeat (CLK_HZ) @(posedge clk);
        check(n_game >= 19 && n_game <= 21, "game_tick ~20 Hz when fast_mode=1");

        if (errors == 0) $display("PASS: tb_clock_tick_gen");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
