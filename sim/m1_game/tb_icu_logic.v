// tb_icu_logic: countdown เริ่ม/หยุด/ถึง 0, เข้า ICU เมื่อ stat=0, รอบ ICU 3 ข้อ,
//               โจทย์ 1/2/3 ตัวแปร x AND/OR/XOR ทุกชุด, สวิตช์นอกโจทย์ไม่มีผล, timeout เมื่อ M5 ไม่ส่ง ready
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module tb_icu_logic;
    reg clk = 0; always #5 clk = ~clk;
    reg rst = 1, game_rst = 0;
    reg tick_1hz = 0, tick_10hz = 0;
    reg in_play = 0, in_icu = 0, any_zero = 0, any_crit = 0, btn_c = 0;
    reg [15:0] sw = 0;
    reg expr_ready = 0; reg [1:0] expr_nvars = 1;
    reg [3:0] v0 = 0, v1 = 0, v2 = 0; reg [1:0] op1 = 0, op2 = 0; reg target = 1;
    wire expr_gen_start, critical_active, icu_trigger, ev_correct, ev_survive, ev_wrong;
    wire [5:0] countdown_sec; wire [1:0] icu_round;

    icu_logic dut (.clk(clk), .rst(rst), .game_rst(game_rst), .tick_1hz(tick_1hz), .tick_10hz(tick_10hz),
        .in_play(in_play), .in_icu(in_icu), .any_zero(any_zero), .any_crit(any_crit),
        .btn_c_pulse(btn_c), .sw(sw),
        .expr_ready(expr_ready), .expr_nvars(expr_nvars), .expr_v0(v0), .expr_v1(v1), .expr_v2(v2),
        .expr_op1(op1), .expr_op2(op2), .expr_target(target), .expr_gen_start(expr_gen_start),
        .critical_active(critical_active), .countdown_sec(countdown_sec),
        .icu_trigger(icu_trigger), .icu_round(icu_round),
        .ev_correct(ev_correct), .ev_survive(ev_survive), .ev_wrong(ev_wrong));

    // tick: 10 Hz ทุก 10 cycle, 1 Hz ทุก 100 cycle
    integer tc = 0;
    always @(posedge clk) begin
        tc <= (tc == 99) ? 0 : tc + 1;
        tick_10hz <= (tc % 10 == 9);
        tick_1hz  <= (tc == 99);
    end

    // ตัวนับเหตุการณ์
    integer n_gen = 0, n_correct = 0, n_survive = 0, n_wrong = 0;
    always @(posedge clk) begin
        if (expr_gen_start) n_gen     <= n_gen + 1;
        if (ev_correct)     n_correct <= n_correct + 1;
        if (ev_survive)     n_survive <= n_survive + 1;
        if (ev_wrong)       n_wrong   <= n_wrong + 1;
    end

    // ตัวสร้างโจทย์จำลอง (แทน icu_expr_gen): เมื่อ gen_start -> 2 cycle แล้วส่ง expr_ready 1 cycle
    reg gen_enable = 1;
    reg gen_d1 = 0, gen_d2 = 0;
    always @(posedge clk) begin
        gen_d1 <= expr_gen_start && gen_enable;
        gen_d2 <= gen_d1;
        expr_ready <= gen_d2;
    end

    integer errors = 0;
    task chk; input [255:0] name; input integer got; input integer exp;
        begin if (got !== exp) begin errors = errors + 1; $display("FAIL %0s: got %0d expected %0d", name, got, exp); end end
    endtask
    task wait_cycles; input integer k; begin repeat (k) @(posedge clk); #1; end endtask
    task press_c; begin @(posedge clk); btn_c <= 1; @(posedge clk); btn_c <= 0; wait_cycles(4); end endtask
    task reset_all; begin
        in_play = 0; in_icu = 0; any_zero = 0; any_crit = 0; sw = 0;
        @(posedge clk); game_rst <= 1; @(posedge clk); game_rst <= 0; wait_cycles(3); end endtask

    // คำนวณค่าโจทย์แยกอิสระ (reference)
    function ref_val; input [1:0] n; input a, b, c; input [1:0] o1, o2;
        reg r1, r2;
        begin
            r1 = (o1 == 0) ? (a & b) : (o1 == 1) ? (a | b) : (a ^ b);
            r2 = (o2 == 0) ? (r1 & c) : (o2 == 1) ? (r1 | c) : (r1 ^ c);
            ref_val = (n == 1) ? a : (n == 2) ? r1 : r2;
        end
    endfunction

    integer nv, o1i, o2i, pat, tg, k;
    integer exp_correct_cnt, exp_wrong_cnt, cases;
    reg a, b, c, val;
    integer c0, w0;

    initial begin
        repeat (4) @(posedge clk); rst <= 0; wait_cycles(3);

        // ======================= 1) countdown =======================
        in_play = 1; any_crit = 0; wait_cycles(200);
        chk("idle critical_active", critical_active, 0); chk("idle countdown=30", countdown_sec, 30);
        chk("idle no trigger", icu_trigger, 0);

        any_crit = 1; #1; chk("critical_active when crit", critical_active, 1);
        wait_cycles(5 * 100 + 50);
        if (countdown_sec > 25 || countdown_sec < 23) begin errors = errors + 1; $display("FAIL countdown after ~5.5 s = %0d", countdown_sec); end
        any_crit = 0; wait_cycles(4);
        chk("countdown reset when all >=20", countdown_sec, 30); chk("critical off", critical_active, 0);
        chk("no trigger after rescue", icu_trigger, 0);

        // นับครบ 30 วินาที -> trigger
        any_crit = 1; wait_cycles(29 * 100 + 30);
        chk("no trigger at ~29 s", icu_trigger, 0);
        wait_cycles(150);
        chk("countdown reaches 0", countdown_sec, 0); chk("trigger at 0", icu_trigger, 1);

        // stat = 0 -> เข้า ICU ทันที ไม่ต้องรอ countdown
        any_crit = 0; wait_cycles(4); chk("idle again", icu_trigger, 0);
        any_zero = 1; #1; chk("any_zero triggers immediately", icu_trigger, 1);
        in_play = 0; #1;  chk("no trigger outside play states", icu_trigger, 0);
        chk("no critical outside play states", critical_active, 0);
        any_zero = 0;

        // ======================= 2) ตรวจโจทย์ทุกแบบ =======================
        reset_all; cases = 0; exp_correct_cnt = 0; exp_wrong_cnt = 0;
        v0 = 4'd3; v1 = 4'd7; v2 = 4'd12;
        for (nv = 1; nv <= 3; nv = nv + 1)
        for (o1i = 0; o1i < 3; o1i = o1i + 1)
        for (o2i = 0; o2i < 3; o2i = o2i + 1)
        for (pat = 0; pat < 8; pat = pat + 1)
        for (tg = 0; tg < 2; tg = tg + 1) begin
            expr_nvars = nv; op1 = o1i; op2 = o2i; target = tg;
            a = pat[0]; b = pat[1]; c = pat[2];
            // สวิตช์อื่นนอกโจทย์สุ่มค่า (ต้องไม่มีผล)
            sw = {$random} & 16'hFFFF;
            sw[3] = a; sw[7] = b; sw[12] = c;
            val = ref_val(nv, a, b, c, o1i, o2i);

            in_icu = 1; in_play = 0;
            wait_cycles(10);                    // เข้า ICU -> gen_start -> ready
            c0 = n_correct; w0 = n_wrong;
            press_c; wait_cycles(3);
            cases = cases + 1;
            if (val == tg) exp_correct_cnt = exp_correct_cnt + 1; else exp_wrong_cnt = exp_wrong_cnt + 1;
            // ตรวจ "ทีละข้อ" ไม่ใช่ยอดรวม (กันข้อถูก/ผิดหักล้างกัน)
            if ((n_correct - c0) !== ((val == tg) ? 1 : 0) || (n_wrong - w0) !== ((val == tg) ? 0 : 1)) begin
                errors = errors + 1;
                $display("FAIL case n=%0d op1=%0d op2=%0d a=%b b=%b c=%b target=%0d: ev_correct+%0d ev_wrong+%0d (expected %s)",
                         nv, o1i, o2i, a, b, c, tg, n_correct - c0, n_wrong - w0, (val == tg) ? "correct" : "wrong");
            end
            in_icu = 0; wait_cycles(3);         // ออก ICU = เคลียร์รอบ
        end
        chk("all cases correct count", n_correct, exp_correct_cnt);
        chk("all cases wrong count",   n_wrong,   exp_wrong_cnt);
        chk("first round never survives", n_survive, 0);
        $display("INFO: %0d expression cases checked (%0d correct, %0d wrong)", cases, exp_correct_cnt, exp_wrong_cnt);

        // ======================= 3) 3 รอบ ถูกหมด = รอด =======================
        reset_all; n_gen = 0; n_correct = 0; n_survive = 0; n_wrong = 0;
        expr_nvars = 2; op1 = `OP_AND; target = 1; v0 = 4'd3; v1 = 4'd7; sw = 16'h0088;   // SW3=1,SW7=1 -> 1
        in_icu = 1; wait_cycles(10);
        chk("ICU round 0", icu_round, 0); chk("gen_start sent once", n_gen, 1);
        press_c; wait_cycles(10);
        chk("round 1 after 1 correct", icu_round, 1); chk("gen_start x2", n_gen, 2); chk("not survived yet", n_survive, 0);
        press_c; wait_cycles(10);
        chk("round 2 after 2 correct", icu_round, 2); chk("gen_start x3", n_gen, 3); chk("still not survived", n_survive, 0);
        press_c; wait_cycles(5);
        chk("3 correct", n_correct, 3); chk("survive after 3rd", n_survive, 1); chk("no wrong", n_wrong, 0);
        in_icu = 0; wait_cycles(3);

        // ======================= 4) ผิดข้อเดียว = ตาย =======================
        reset_all; n_gen = 0; n_correct = 0; n_survive = 0; n_wrong = 0;
        in_icu = 1; wait_cycles(10);
        sw = 16'h0088; press_c; wait_cycles(10);          // ข้อ 1 ถูก
        sw = 16'h0000; press_c; wait_cycles(5);           // ข้อ 2 ผิด (SW3 AND SW7 = 0 แต่ target = 1)
        chk("1 correct", n_correct, 1); chk("died on 2nd", n_wrong, 1); chk("no survive", n_survive, 0);
        in_icu = 0; wait_cycles(3);

        // ======================= 5) BTNC ก่อนโจทย์พร้อมไม่ถูกนับ =======================
        reset_all; n_correct = 0; n_wrong = 0; gen_enable = 0;
        in_icu = 1; wait_cycles(3); sw = 16'h0088; press_c;
        chk("BTNC before ready ignored (correct)", n_correct, 0); chk("BTNC before ready ignored (wrong)", n_wrong, 0);

        // ======================= 6) timeout: icu_expr_gen ไม่ตอบ (M5 ยังเป็นโมดูลเปล่า) =======================
        wait_cycles(150);                                  // > 1.0 s
        press_c; wait_cycles(3);
        chk("timeout fallback accepts answer", n_correct + n_wrong, 1);
        in_icu = 0; gen_enable = 1; wait_cycles(3);

        // ======================= 7) Game Reset =======================
        reset_all; chk("game_rst clears round", icu_round, 0); chk("game_rst clears countdown", countdown_sec, 30);

        if (errors == 0) $display("PASS: tb_icu_logic");
        else             $display("FAIL: tb_icu_logic errors=%0d", errors);
        $finish;
    end
endmodule
`default_nettype wire
