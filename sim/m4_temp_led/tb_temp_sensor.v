// =============================================================================
// tb_temp_sensor.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// Whole chain: temp_sensor (i2c_temp_ctrl + temp_classifier) talking to a
// behavioural ADT7420. Simulates a finger on the chip:
//   room 25 °C -> baseline_ready, NORMAL
//   finger: baseline + (W+H)/2 -> WARM, baseline + H + 8 -> HOT,
//   cooling to baseline + H - Y -> still HOT, release: back to 25 °C -> NORMAL
//   (W/H/Y = TEMP_WARM_DELTA / TEMP_HOT_DELTA / TEMP_HYST from sensepet_defs.vh)
//   chip unplugged -> i2c_error = 1 and temp_level = NORMAL
// Run: ./sim/run.sh sim/m4_temp_led/tb_temp_sensor.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_temp_sensor;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    // fast tick for sim: 1 cycle every 10 clocks
    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 9) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 9);
    end

    // ---- DUT (short timing so the sim is quick)
    wire scl_drive_low, sda_drive_low;
    wire signed [`TEMP_W-1:0] temp_raw, temp_baseline;
    wire temp_valid, i2c_error, baseline_ready;
    wire [`TLVL_W-1:0] temp_level;
    reg  slave_low = 1'b0;

    wire scl = ~scl_drive_low;
    wire sda = ~(sda_drive_low | slave_low);

    temp_sensor #(.I2C_QUARTER(5), .POLL_MS(20), .DRIFT_MS(60000)) dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .scl_drive_low(scl_drive_low), .sda_drive_low(sda_drive_low), .sda_in(sda),
        .temp_raw(temp_raw), .temp_valid(temp_valid),
        .temp_baseline(temp_baseline), .baseline_ready(baseline_ready),
        .temp_level(temp_level), .i2c_error(i2c_error)
    );

    // =========================================================================
    // Behavioural ADT7420 slave
    // =========================================================================
    reg        chip_on   = 1'b1;
    reg [7:0]  chip_msb  = 8'h0C;
    reg [7:0]  chip_lsb  = 8'h80;
    reg [7:0]  reg_ptr   = 8'hFF;

    reg        active    = 1'b0;   // addressed and taking part
    reg        addr_ph   = 1'b0;   // next byte is an address byte
    reg        skip_neg  = 1'b0;   // ignore the SCL fall right after (R)START
    reg        tx_mode   = 1'b0;   // slave is sending data
    reg        rw        = 1'b0;
    reg        txb       = 1'b0;   // 0 = sending MSB, 1 = LSB
    reg        mack      = 1'b0;   // master ACK seen in last slot
    reg [3:0]  bitc      = 4'd0;
    reg [7:0]  sh        = 8'd0;

    integer n_start = 0, n_stop = 0, n_mack = 0, n_mnack = 0;
    integer errors  = 0;


    // START / repeated START: SDA falls while SCL high
    always @(negedge sda) if (scl && !rst) begin
        n_start  = n_start + 1;
        active   = 1'b1;
        addr_ph  = 1'b1;
        tx_mode  = 1'b0;
        skip_neg = 1'b1;
        bitc     = 4'd0;
        slave_low = 1'b0;
    end

    // STOP: SDA rises while SCL high
    always @(posedge sda) if (scl && !rst) begin
        n_stop   = n_stop + 1;
        active   = 1'b0;
        tx_mode  = 1'b0;
        slave_low = 1'b0;
    end

    always @(posedge scl) if (active) begin
        if (bitc < 8 && !tx_mode) sh = {sh[6:0], sda};
        if (bitc == 8 && tx_mode) begin
            mack = ~sda;
            if (mack) n_mack = n_mack + 1; else n_mnack = n_mnack + 1;
        end
    end

    always @(negedge scl) if (active) begin
        if (skip_neg) begin
            skip_neg = 1'b0;
        end else begin
            bitc = bitc + 1;
            if (bitc == 8) begin                   // entering ACK slot
                if (tx_mode) begin
                    slave_low = 1'b0;              // master ACKs / NACKs
                end else if (addr_ph) begin
                    if (chip_on && sh[7:1] == `ADT7420_ADDR) begin
                        slave_low = 1'b1;
                        rw        = sh[0];
                    end else begin
                        slave_low = 1'b0;          // NACK, drop out
                        active    = 1'b0;
                    end
                end else begin
                    reg_ptr   = sh;                // register pointer write
                    slave_low = 1'b1;
                end
            end else if (bitc == 9) begin          // ACK slot finished
                bitc = 0;
                if (tx_mode) begin
                    if (mack) begin
                        txb       = 1'b1;
                        slave_low = ~chip_lsb[7];
                    end else begin
                        tx_mode   = 1'b0;
                        slave_low = 1'b0;
                    end
                end else begin
                    slave_low = 1'b0;
                    if (addr_ph && rw) begin
                        tx_mode   = 1'b1;
                        txb       = 1'b0;
                        slave_low = ~chip_msb[7];
                    end
                    addr_ph = 1'b0;
                end
            end else if (tx_mode) begin
                slave_low = ~(txb ? chip_lsb[7 - bitc] : chip_msb[7 - bitc]);
            end
        end
    end

    // Any SDA change while SCL is high, other than the expected START/STOP,
    // shows up as an extra START/STOP and fails the count checks above.
    // =========================================================================

    task check(input cond, input [8*64-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s  (t=%0t)", msg, $time);
            end
        end
    endtask

    // wait for the end of one transaction (temp_valid pulse or error level)
    task wait_transaction;
        integer s0;
        begin
            s0 = n_stop;
            wait (n_stop == s0 + 1);
            repeat (10) @(posedge clk);
        end
    endtask

    localparam integer W = `TEMP_WARM_DELTA;
    localparam integer H = `TEMP_HOT_DELTA;
    localparam integer Y = `TEMP_HYST;

    // set the fake chip to a temperature in 1/16 °C
    task set_temp(input integer t16);
        reg [15:0] w;
        begin
            w = t16 << 3;
            chip_msb = w[15:8];
            chip_lsb = w[7:0];
        end
    endtask

    task readings(input integer n);
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) @(posedge temp_valid);
            repeat (5) @(posedge clk);
        end
    endtask

    initial begin
        $dumpfile("tb_temp_sensor.vcd");
        $dumpvars(0, tb_temp_sensor);

        set_temp(400);                       // 25.0 °C
        repeat (5) @(posedge clk);
        rst = 1'b0;

        readings(4);
        check(baseline_ready == 1'b0, "not ready after 4 readings");
        check(temp_level == `TEMP_NORMAL, "NORMAL while collecting baseline");
        readings(4);
        check(baseline_ready == 1'b1, "baseline_ready after 8 readings");
        check(temp_baseline == 13'sd400, "baseline = 400 (25.0 C)");
        check(i2c_error == 1'b0, "i2c_error = 0");
        check(temp_level == `TEMP_NORMAL, "room temperature -> NORMAL");

        set_temp(400 + (W + H) / 2); readings(1);
        check(temp_level == `TEMP_WARM, "finger, between W and H -> WARM");
        set_temp(400 + H + 8); readings(1);
        check(temp_level == `TEMP_HOT, "finger, above H -> HOT");
        set_temp(400 + H - Y); readings(1);  // cooling, inside hysteresis
        check(temp_level == `TEMP_HOT, "cooling to H-Y -> still HOT (hyst)");
        set_temp(400); readings(1);          // finger released
        check(temp_level == `TEMP_NORMAL, "release -> NORMAL");

        chip_on = 1'b0;
        wait_transaction;
        check(i2c_error == 1'b1, "chip gone -> i2c_error = 1");
        check(temp_level == `TEMP_NORMAL, "chip gone -> NORMAL");
        chip_on = 1'b1; set_temp(400 + H + 12);
        readings(1);
        check(i2c_error == 1'b0, "chip back -> i2c_error = 0");
        check(temp_level == `TEMP_HOT, "chip back, above H -> HOT");

        if (errors == 0) $display("PASS: tb_temp_sensor");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end

    initial begin
        #20_000_000;
        $display("FAIL: timeout");
        $finish;
    end
endmodule

`default_nettype wire
