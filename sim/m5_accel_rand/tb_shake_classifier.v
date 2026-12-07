// =============================================================================
// tb_shake_classifier.v  —  เจ้าของ: Warattaya (M5)
// ป้อนค่า X/Y/Z ตรงๆ (ไม่ผ่าน SPI) แล้วเช็ค:
//   1) sample แรกหลัง reset ไม่ทำให้เกิด event (ไม่มีค่าก่อนหน้าให้เทียบ)
//   2) วางนิ่ง / สั่นเบาๆ / เคาะโต๊ะ (ต่ำกว่า TH1) -> ไม่มี event
//   3) เขย่าเบา / กลาง / แรง -> Level 1 / 2 / 3 ตรง
//   4) shake_amt: Level 2 อยู่ในช่วง 5..20 และโตตามแรง ; Level อื่น = 0
//   5) shake_level / shake_amt ค้างหลัง event
//   6) เขย่าแรงต่อเนื่อง 1 วินาที -> event ห่างกันอย่างน้อย 300 ms
//   7) แรงมากจนผลรวมเกิน 4095 -> shake_mag ตัดที่ 4095 ไม่ล้น
// เวลาใน tb: 1 ms = 100 cycle (tick_1khz ทุก 100 cycle) ; sample ทุก 10 ms
// รัน: ./sim/run.sh sim/m5_accel_rand/tb_shake_classifier.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_shake_classifier;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    // ---- tick ปลอม: 1 ms = 100 cycle
    reg tick_1khz = 1'b0;
    integer tcnt = 0, ms_now = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 99) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 99);
        if (tcnt == 99) ms_now <= ms_now + 1;
    end

    reg signed [`ACC_W-1:0] ax = 0, ay = 0, az = 0;
    reg accel_valid = 1'b0;
    wire [`ACC_W-1:0]   shake_mag;
    wire                shake_event;
    wire [`SHAKE_W-1:0] shake_level;
    wire [6:0]          shake_amt;

    shake_classifier dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .accel_x(ax), .accel_y(ay), .accel_z(az), .accel_valid(accel_valid),
        .shake_mag(shake_mag), .shake_event(shake_event),
        .shake_level(shake_level), .shake_amt(shake_amt)
    );

    integer errors = 0;
    task fail(input [8*240-1:0] msg);
        begin
            errors = errors + 1;
            if (errors <= 20) $display("FAIL: %0s  (t=%0t)", msg, $time);
        end
    endtask

    // ---- บันทึก event
    integer ev_cnt = 0, last_ev_ms = -100000, min_ev_gap = 100000;
    reg [`SHAKE_W-1:0] ev_level;
    reg [6:0]          ev_amt;
    always @(posedge clk) if (shake_event) begin
        ev_cnt   <= ev_cnt + 1;
        ev_level <= shake_level;
        ev_amt   <= shake_amt;
        if (ms_now - last_ev_ms < min_ev_gap) min_ev_gap <= ms_now - last_ev_ms;
        last_ev_ms <= ms_now;
        if (shake_level == `SHAKE_NONE) fail("event with level NONE");
        if (shake_level != `SHAKE_L2 && shake_amt != 0) fail("shake_amt != 0 for non-Level-2 event");
        if (shake_level == `SHAKE_L2 && (shake_amt < `SHAKE_AMT_MIN || shake_amt > `SHAKE_AMT_MAX))
            fail("Level 2 shake_amt outside 5..20");
    end

    // ---- ส่ง 1 sample แล้วรอ 10 ms
    task sample(input integer x, input integer y, input integer z);
        begin
            @(posedge clk); #1;
            ax = x; ay = y; az = z;
            accel_valid = 1'b1;
            @(posedge clk); #1 accel_valid = 1'b0;
            repeat (998) @(posedge clk);
        end
    endtask

    // ---- วางนิ่ง n sample (แกน z = 1000 mg จากแรงโน้มถ่วง)
    task still(input integer n);
        integer i;
        for (i = 0; i < n; i = i + 1) sample(0, 0, 1000);
    endtask

    // ---- เขย่า 1 ครั้ง: ค่า x กระโดดไป d แล้วกลับ -> mag = |d| (2 sample ติดกัน)
    //      แล้ววางนิ่งต่อให้พ้นหน้าต่าง + cooldown (40 sample = 400 ms)
    task one_shake(input integer d);
        begin
            sample(d, 0, 1000);
            sample(0, 0, 1000);
            still(40);
        end
    endtask

    // ---- เช็คว่ามี event ใหม่ 1 ครั้ง ระดับและ amt ตามที่คาด
    task expect_event(input integer ev_before, input [1:0] lvl, input integer amt_lo, input integer amt_hi,
                      input [8*60-1:0] name);
        begin
            if (ev_cnt != ev_before + 1) begin
                fail(name);
                $display("      events: expected 1, got %0d", ev_cnt - ev_before);
            end else if (ev_level != lvl || ev_amt < amt_lo || ev_amt > amt_hi) begin
                fail(name);
                $display("      level=%0d amt=%0d (expected level %0d, amt %0d..%0d)",
                         ev_level, ev_amt, lvl, amt_lo, amt_hi);
            end
        end
    endtask

    integer ev_before, i;
    integer amt_lo_force, amt_hi_force;

    initial begin
        $dumpfile("tb_shake_classifier.vcd");
        $dumpvars(0, tb_shake_classifier);

        repeat (10) @(posedge clk);
        rst = 1'b0;

        // ---- 1) sample แรก + วางนิ่ง 1 วินาที
        still(100);
        if (ev_cnt != 0) fail("event while still / on first sample");

        // ---- 2) สั่นเบาๆ (±100 ที่แกน x -> mag 200) 1 วินาที และเคาะโต๊ะ 1 ครั้ง (mag 250)
        for (i = 0; i < 50; i = i + 1) begin
            sample( 100, 0, 1000);
            sample(-100, 0, 1000);
        end
        still(5);
        one_shake(250);
        if (ev_cnt != 0) fail("event from vibration/knock below TH1");

        // ---- 3) เบา: mag 400 -> Level 1
        ev_before = ev_cnt; one_shake(400);
        expect_event(ev_before, `SHAKE_L1, 0, 0, "light shake should be Level 1");

        // ---- 4) กลาง: mag 800 / 1000 / 1599 -> Level 2, amt 5 / 8 / 20
        ev_before = ev_cnt; one_shake(800);
        expect_event(ev_before, `SHAKE_L2, 5, 5, "medium 800 -> Level 2 amt 5");
        ev_before = ev_cnt; one_shake(1000);
        expect_event(ev_before, `SHAKE_L2, 8, 8, "medium 1000 -> Level 2 amt 8");
        ev_before = ev_cnt; one_shake(1599);
        expect_event(ev_before, `SHAKE_L2, 19, 20, "medium 1599 -> Level 2 amt ~20");

        // ---- 5) แรง: mag 2000 -> Level 3 และค่าค้างหลัง event
        ev_before = ev_cnt; one_shake(2000);
        expect_event(ev_before, `SHAKE_L3, 0, 0, "strong 2000 -> Level 3");
        still(20);
        if (shake_level != `SHAKE_L3 || shake_amt != 0) fail("shake_level/amt not held after event");

        // ---- 6) เขย่าแรงต่อเนื่อง 1 วินาที (x สลับ ±1000 -> mag 2000 ทุก sample)
        ev_before = ev_cnt;
        min_ev_gap = 100000;
        for (i = 0; i < 50; i = i + 1) begin
            sample( 1000, 0, 1000);
            sample(-1000, 0, 1000);
        end
        still(40);
        if (ev_cnt - ev_before < 2) fail("continuous shake for 1 s gave fewer than 2 events");
        if (ev_cnt - ev_before > 4) fail("continuous shake for 1 s gave too many events");
        if (min_ev_gap < `SHAKE_COOLDOWN_MS) fail("events closer than 300 ms");
        $display("  continuous 1 s: %0d events, min gap %0d ms", ev_cnt - ev_before, min_ev_gap);

        // ---- 7) แรงมาก 3 แกนพร้อมกัน (ผลรวม 12000) -> mag ตัดที่ 4095
        ev_before = ev_cnt;
        sample(-2000, -2000, -2000);
        sample( 2000,  2000,  2000);
        repeat (8) sample(2000, 2000, 2000);       // ให้จบหน้าต่างที่มีค่าสูงสุดนี้
        if (shake_mag != 12'd4095) fail("shake_mag did not saturate at 4095");
        if (ev_cnt != ev_before + 1 || ev_level != `SHAKE_L3) fail("huge shake not Level 3");
        still(40);

        if (errors == 0) $display("PASS: tb_shake_classifier (%0d events total)", ev_cnt);
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
