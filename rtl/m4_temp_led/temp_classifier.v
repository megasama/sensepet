// =============================================================================
// temp_classifier.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// 1) Baseline: average of the first `TEMP_BASE_SAMPLES (8) valid readings
//    (sum >>> 3). baseline_ready goes high after that and stays high.
// 2) Level from delta = temp_raw - temp_baseline:
//       delta >= `TEMP_HOT_DELTA  (48 = +3.0 °C) -> HOT
//       delta >= `TEMP_WARM_DELTA (24 = +1.5 °C) -> WARM
//       otherwise                                -> NORMAL
//    Hysteresis: a level only drops once delta < threshold - `TEMP_HYST (8),
//    so the level does not flicker when the reading sits on a threshold.
// 3) Drift tracking: while the level stays NORMAL, the baseline moves 1 LSB
//    toward the latest reading every DRIFT_MS (10 s). The board warms up by
//    itself after power-on; this keeps the pet from slowly becoming "Warm".
// 4) temp_level is NORMAL until baseline_ready, and while i2c_error = 1
//    (no false Warm/Hot from a missing or invalid reading).
// Only rst (CPU RESET) clears the baseline; Game Reset does not reach here.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module temp_classifier #(
    parameter integer DRIFT_MS = 10_000
)(
    input  wire                      clk,
    input  wire                      rst,
    input  wire                      tick_1khz,
    input  wire signed [`TEMP_W-1:0] temp_raw,
    input  wire                      temp_valid,
    input  wire                      i2c_error,
    output reg  signed [`TEMP_W-1:0] temp_baseline,
    output reg                       baseline_ready,
    output reg  [`TLVL_W-1:0]        temp_level
);
    localparam integer W = `TEMP_W + 1;   // delta width (13-bit - 13-bit)

    localparam signed [W-1:0] WARM_ON  = `TEMP_WARM_DELTA;
    localparam signed [W-1:0] HOT_ON   = `TEMP_HOT_DELTA;
    localparam signed [W-1:0] WARM_OFF = `TEMP_WARM_DELTA - `TEMP_HYST;
    localparam signed [W-1:0] HOT_OFF  = `TEMP_HOT_DELTA  - `TEMP_HYST;

    reg signed [`TEMP_W+2:0] sum;         // 8 x 13-bit fits in 16 bits
    reg [3:0]                n_samples;
    reg signed [`TEMP_W-1:0] last_raw;
    reg [15:0]               drift_cnt;
    reg [`TLVL_W-1:0]        level;       // level from the readings (ignores error)

    wire signed [W-1:0] delta = temp_raw - temp_baseline;   // both sign-extended
    wire signed [`TEMP_W+2:0] sum_next = sum + temp_raw;

    // next level with hysteresis
    reg [`TLVL_W-1:0] level_next;
    always @(*) begin
        level_next = level;
        case (level)
            `TEMP_HOT: begin
                if (delta < HOT_OFF)
                    level_next = (delta < WARM_OFF) ? `TEMP_NORMAL : `TEMP_WARM;
            end
            `TEMP_WARM: begin
                if (delta >= HOT_ON)        level_next = `TEMP_HOT;
                else if (delta < WARM_OFF)  level_next = `TEMP_NORMAL;
            end
            default: begin
                if (delta >= HOT_ON)        level_next = `TEMP_HOT;
                else if (delta >= WARM_ON)  level_next = `TEMP_WARM;
                else                        level_next = `TEMP_NORMAL;
            end
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            sum            <= 0;
            n_samples      <= 4'd0;
            last_raw       <= 0;
            drift_cnt      <= 16'd0;
            level          <= `TEMP_NORMAL;
            temp_baseline  <= 0;
            baseline_ready <= 1'b0;
            temp_level     <= `TEMP_NORMAL;
        end else begin
            if (temp_valid) last_raw <= temp_raw;

            if (!baseline_ready) begin
                // ---- collect the first samples
                if (temp_valid) begin
                    if (n_samples == `TEMP_BASE_SAMPLES - 1) begin
                        temp_baseline  <= sum_next >>> 3;
                        baseline_ready <= 1'b1;
                    end else begin
                        sum       <= sum_next;
                        n_samples <= n_samples + 4'd1;
                    end
                end
            end else begin
                if (temp_valid) level <= level_next;

                // ---- drift: only while NORMAL, restart the timer otherwise
                if (level != `TEMP_NORMAL || i2c_error) begin
                    drift_cnt <= 16'd0;
                end else if (tick_1khz) begin
                    if (drift_cnt == DRIFT_MS - 1) begin
                        drift_cnt <= 16'd0;
                        if (last_raw > temp_baseline)
                            temp_baseline <= temp_baseline + 13'sd1;
                        else if (last_raw < temp_baseline)
                            temp_baseline <= temp_baseline - 13'sd1;
                    end else begin
                        drift_cnt <= drift_cnt + 16'd1;
                    end
                end
            end

            temp_level <= (baseline_ready && !i2c_error) ? level : `TEMP_NORMAL;
        end
    end
endmodule

`default_nettype wire
