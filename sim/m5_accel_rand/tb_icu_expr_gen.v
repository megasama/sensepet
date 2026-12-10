// =============================================================================
// tb_icu_expr_gen.v  —  เจ้าของ: Warattaya (M5)
// ทดสอบ icu_expr_gen ด้วยโจทย์ 1000 ข้อ:
//   - expr_ready เป็น pulse 1 cycle ทุกครั้งหลัง gen_start
//   - nvars 1..3, ตัวแปรที่ใช้ไม่ซ้ำกัน, ตัวที่ไม่ใช้ = 0
//   - op ที่ใช้เป็น AND หรือ OR เท่านั้น (ทีมตกลงไม่ใช้ XOR), op ที่ไม่ใช้ = OP_AND
//   - ทุกโจทย์มีคำตอบ: ไล่ทุก input 2^n แบบ ต้องเจออย่างน้อย 1 แบบที่ได้ target
//   - output ค้างค่าเดิมระหว่างรอ gen_start ครั้งถัดไป
//   - เจอครบ: nvars 1/2/3, op AND/OR, target 0/1 และไม่เคยเจอ XOR
//   - โจทย์ไม่ซ้ำกันติดๆ ตลอด (สุ่มจริง)
// รัน: ./sim/run.sh sim/m5_accel_rand/tb_icu_expr_gen.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_icu_expr_gen;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg  gen_start = 1'b0;
    wire expr_ready;
    wire [1:0]        nvars;
    wire [`VAR_W-1:0] v0, v1, v2;
    wire [`OP_W-1:0]  op1, op2;
    wire              target;
    wire [15:0]       rnd;

    icu_expr_gen dut (
        .clk(clk), .rst(rst), .gen_start(gen_start),
        .expr_ready(expr_ready), .expr_nvars(nvars),
        .expr_v0(v0), .expr_v1(v1), .expr_v2(v2),
        .expr_op1(op1), .expr_op2(op2), .expr_target(target),
        .rnd(rnd)
    );

    integer errors = 0;
    task fail(input [8*240-1:0] msg);
        begin
            errors = errors + 1;
            if (errors <= 20) $display("FAIL: %0s  (t=%0t)", msg, $time);
        end
    endtask

    // ---- คำนวณค่าของโจทย์ เหมือนที่ M1 จะตรวจ
    function apply_op(input a, input b, input [1:0] op);
        case (op)
            `OP_AND: apply_op = a & b;
            `OP_OR:  apply_op = a | b;
            default: apply_op = a ^ b;     // OP_XOR
        endcase
    endfunction

    function eval_expr(input [2:0] bits);  // bits[0]=ค่าสวิตช์ v0, bits[1]=v1, bits[2]=v2
        reg t;
        begin
            t = bits[0];
            if (nvars >= 2) t = apply_op(t, bits[1], op1);
            if (nvars == 3) t = apply_op(t, bits[2], op2);
            eval_expr = t;
        end
    endfunction

    // ---- สถิติ
    integer cnt_n [1:3];
    integer cnt_op [0:2];
    integer cnt_t [0:1];
    integer same_as_prev = 0;
    integer k, j, wait_cyc, solvable, ready_cnt, max_wait;
    reg [21:0] snap, prev;  // เก็บโจทย์ทั้งก้อนไว้เทียบ

    initial begin
        $dumpfile("tb_icu_expr_gen.vcd");
        $dumpvars(0, tb_icu_expr_gen);
        for (k = 1; k <= 3; k = k + 1) cnt_n[k] = 0;
        for (k = 0; k <= 2; k = k + 1) cnt_op[k] = 0;
        cnt_t[0] = 0; cnt_t[1] = 0;
        prev = 22'h3FFFFF;
        max_wait = 0;

        repeat (5) @(posedge clk);
        rst = 1'b0;
        @(posedge clk); #1;

        // ค่าหลัง reset ต้องเป็นโจทย์ที่ใช้ได้
        if (nvars == 0) fail("nvars = 0 after reset");

        for (k = 0; k < 1000; k = k + 1) begin
            // รอจำนวน cycle สุ่มๆ ก่อนกด (เหมือนคนกดไม่ตรงจังหวะ)
            repeat (1 + (k * 37) % 23) @(posedge clk);
            #1 gen_start = 1'b1;
            @(posedge clk); #1 gen_start = 1'b0;

            // รอ expr_ready (ไม่ควรเกิน 400 cycle)
            wait_cyc = 0;
            while (!expr_ready && wait_cyc < 400) begin
                @(posedge clk); #1;
                wait_cyc = wait_cyc + 1;
            end
            if (!expr_ready) fail("no expr_ready within 400 cycles");
            if (wait_cyc > max_wait) max_wait = wait_cyc;

            // ready ต้องเป็น pulse 1 cycle
            @(posedge clk); #1;
            if (expr_ready) fail("expr_ready longer than 1 cycle");

            // ---- ตรวจกฎ
            if (nvars < 1 || nvars > 3) fail("nvars not in 1..3");
            if (nvars >= 2 && v0 == v1) fail("v0 == v1");
            if (nvars == 3 && (v2 == v0 || v2 == v1)) fail("v2 duplicates v0/v1");
            if (nvars < 2 && v1 != 0) fail("unused v1 != 0");
            if (nvars < 3 && v2 != 0) fail("unused v2 != 0");
            if (op1 == 2'd3 || op2 == 2'd3) fail("op == 3");
            if (op1 == `OP_XOR || op2 == `OP_XOR) fail("XOR produced (team uses AND/OR only)");
            if (nvars < 2 && op1 != `OP_AND) fail("unused op1 != OP_AND");
            if (nvars < 3 && op2 != `OP_AND) fail("unused op2 != OP_AND");

            // ---- ทุกโจทย์ต้องมีคำตอบ: ไล่ input ทุกแบบของตัวแปรที่ใช้
            solvable = 0;
            for (j = 0; j < (1 << nvars); j = j + 1)
                if (eval_expr(j[2:0]) == target) solvable = 1;
            if (!solvable) fail("expression has no solution");

            // ---- สถิติ
            if (nvars >= 1 && nvars <= 3) cnt_n[nvars] = cnt_n[nvars] + 1;
            if (nvars >= 2 && op1 <= 2) cnt_op[op1] = cnt_op[op1] + 1;
            if (nvars == 3 && op2 <= 2) cnt_op[op2] = cnt_op[op2] + 1;
            cnt_t[target] = cnt_t[target] + 1;
            snap = {nvars, v0, v1, v2, op1, op2, target};
            if (snap == prev) same_as_prev = same_as_prev + 1;
            prev = snap;

            // ---- output ต้องค้างระหว่างรอ (ไม่มี gen_start)
            ready_cnt = 0;
            repeat (50) begin
                @(posedge clk); #1;
                if ({nvars, v0, v1, v2, op1, op2, target} != snap) fail("outputs changed without gen_start");
                if (expr_ready) ready_cnt = ready_cnt + 1;
            end
            if (ready_cnt != 0) fail("expr_ready without gen_start");
        end

        // ---- ต้องเจอครบทุกแบบ
        for (k = 1; k <= 3; k = k + 1) if (cnt_n[k] == 0) fail("some nvars value never produced");
        if (cnt_op[`OP_AND] == 0 || cnt_op[`OP_OR] == 0) fail("AND or OR never produced");
        if (cnt_op[`OP_XOR] != 0) fail("XOR produced");
        if (cnt_t[0] == 0 || cnt_t[1] == 0) fail("target never both 0 and 1");
        if (same_as_prev > 50) fail("too many repeats of previous expression");

        $display("  สถิติ: nvars 1/2/3 = %0d/%0d/%0d ; AND/OR/XOR = %0d/%0d/%0d ; target 0/1 = %0d/%0d",
                 cnt_n[1], cnt_n[2], cnt_n[3], cnt_op[0], cnt_op[1], cnt_op[2], cnt_t[0], cnt_t[1]);
        $display("  ใช้เวลาสุ่มนานสุด %0d cycle ; ซ้ำกับข้อก่อนหน้า %0d ครั้ง", max_wait, same_as_prev);

        if (errors == 0) $display("PASS: tb_icu_expr_gen (1000 expressions)");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
