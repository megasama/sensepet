// =============================================================================
// tb_temp_classifier.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// Feeds temperature readings by hand and checks:
//   - temp_level stays NORMAL before the baseline is ready
//   - baseline = average of the first 8 readings, baseline_ready = 1
//   - every threshold edge, computed from sensepet_defs.vh so the test still
//     passes after the team tunes TEMP_WARM_DELTA / TEMP_HOT_DELTA / TEMP_HYST:
//       W-1 -> NORMAL, W -> WARM, H -> HOT, H-Y -> still HOT (hysteresis),
//       H-Y-1 -> WARM, W-Y -> still WARM (hysteresis), W-Y-1 -> NORMAL
//     (W = WARM_DELTA, H = HOT_DELTA, Y = HYST)
//   - 2H then straight to +0 -> NORMAL (big drop skips WARM)
//   - i2c_error forces NORMAL
//   - drift: baseline moves 1 LSB toward the reading every DRIFT_MS while NORMAL,
//            and does not move while WARM/HOT
//   - negative temperatures work (signed)
// Run: ./sim/run.sh sim/m4_temp_led/tb_temp_classifier.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_temp_classifier;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 9) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 9);
    end

    reg  signed [`TEMP_W-1:0] temp_raw = 0;
    reg                       temp_valid = 1'b0;
    reg                       i2c_error = 1'b0;
    wire signed [`TEMP_W-1:0] temp_baseline;
    wire                      baseline_ready;
    wire [`TLVL_W-1:0]        temp_level;

    // DRIFT_MS = 50 ticks = 500 clocks in this sim
    temp_classifier #(.DRIFT_MS(50)) dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .temp_raw(temp_raw), .temp_valid(temp_valid), .i2c_error(i2c_error),
        .temp_baseline(temp_baseline), .baseline_ready(baseline_ready),
        .temp_level(temp_level)
    );

    integer errors = 0;
    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s  (t=%0t) level=%0d base=%0d", msg, $time,
                         temp_level, temp_baseline);
            end
        end
    endtask

    // one reading = 1-cycle temp_valid pulse
    task sample(input signed [`TEMP_W-1:0] v);
        begin
            @(posedge clk);
            temp_raw   <= v;
            temp_valid <= 1'b1;
            @(posedge clk);
            temp_valid <= 1'b0;
            repeat (3) @(posedge clk);
        end
    endtask

    integer i;
    reg signed [`TEMP_W-1:0] b0;

    // thresholds from sensepet_defs.vh (whatever the team tunes them to)
    localparam integer W = `TEMP_WARM_DELTA;
    localparam integer H = `TEMP_HOT_DELTA;
    localparam integer Y = `TEMP_HYST;
    localparam integer D = W - Y - 1;   // drops HOT straight to NORMAL (drift test)

    initial begin
        $dumpfile("tb_temp_classifier.vcd");
        $dumpvars(0, tb_temp_classifier);

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // ---- baseline from 8 readings around 25 °C (400): avg = 401
        sample(398); sample(400); sample(402); sample(399);
        sample(401); sample(403); sample(400);
        check(baseline_ready == 1'b0, "not ready after 7 readings");
        check(temp_level == `TEMP_NORMAL, "NORMAL before baseline ready");
        sample(405);   // sum = 3208 -> 401
        check(baseline_ready == 1'b1, "ready after 8 readings");
        check(temp_baseline == 13'sd401, "baseline = average of first 8 = 401");
        b0 = temp_baseline;
        $display("  baseline = %0d (%0d.%04d C)", b0, b0 / 16, (b0 % 16) * 625);

        // ---- level + hysteresis, from the thresholds in sensepet_defs.vh
        $display("  thresholds: WARM +%0d, HOT +%0d, HYST %0d", W, H, Y);
        sample(b0 + W - 1);     check(temp_level == `TEMP_NORMAL, "W-1 -> NORMAL");
        sample(b0 + W);         check(temp_level == `TEMP_WARM,   "W (exact) -> WARM");
        sample(b0 + H - 1);     check(temp_level == `TEMP_WARM,   "H-1 -> still WARM");
        sample(b0 + H);         check(temp_level == `TEMP_HOT,    "H (exact) -> HOT");
        sample(b0 + H - Y);     check(temp_level == `TEMP_HOT,    "H-Y -> still HOT (hyst)");
        sample(b0 + H - Y - 1); check(temp_level == `TEMP_WARM,   "H-Y-1 -> WARM");
        sample(b0 + W - Y);     check(temp_level == `TEMP_WARM,   "W-Y -> still WARM (hyst)");
        sample(b0 + W - Y - 1); check(temp_level == `TEMP_NORMAL, "W-Y-1 -> NORMAL");
        sample(b0 + W + 1);     check(temp_level == `TEMP_WARM,   "W+1 -> WARM again");
        sample(b0 + 2 * H); sample(b0 + 0);
        check(temp_level == `TEMP_NORMAL, "HOT -> +0 drops straight to NORMAL");
        sample(b0 - 40); check(temp_level == `TEMP_NORMAL, "cooler than baseline -> NORMAL");

        // ---- i2c_error forces NORMAL
        sample(b0 + H + 10); check(temp_level == `TEMP_HOT, "H+10 -> HOT");
        i2c_error = 1'b1; repeat (3) @(posedge clk);
        check(temp_level == `TEMP_NORMAL, "i2c_error -> NORMAL");
        i2c_error = 1'b0; repeat (3) @(posedge clk);
        check(temp_level == `TEMP_HOT, "error cleared -> back to HOT");

        // ---- no drift while HOT
        repeat (2000) @(posedge clk);       // 4 x DRIFT_MS
        check(temp_baseline == b0, "no drift while HOT");

        // ---- drift while NORMAL: reading W-Y-1 above -> baseline creeps up 1 LSB per DRIFT_MS
        sample(b0 + D);
        check(temp_level == `TEMP_NORMAL, "W-Y-1 -> NORMAL for drift test");
        repeat (2100) @(posedge clk);       // ~4 x DRIFT_MS
        check(temp_baseline >= b0 + ((D < 3) ? D : 3) && temp_baseline <= b0 + ((D < 5) ? D : 5),
              "drift up ~4 LSB in 4 periods");
        $display("  after drift up: baseline = %0d", temp_baseline);
        repeat (12000) @(posedge clk);      // long enough to reach the reading
        check(temp_baseline == b0 + D, "drift stops at the reading");

        // ---- negative temperatures (reset, baseline at -5 °C = -80)
        rst = 1'b1; repeat (3) @(posedge clk); rst = 1'b0;
        check(baseline_ready == 1'b0, "CPU reset clears baseline");
        for (i = 0; i < 8; i = i + 1) sample(-80);
        check(temp_baseline == -13'sd80, "negative baseline = -80");
        sample(-80 + W); check(temp_level == `TEMP_WARM, "negative: +W -> WARM");
        sample(-80 + H); check(temp_level == `TEMP_HOT,  "negative: +H -> HOT");

        if (errors == 0) $display("PASS: tb_temp_classifier");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
