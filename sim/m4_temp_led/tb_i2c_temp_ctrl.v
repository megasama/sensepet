// =============================================================================
// tb_i2c_temp_ctrl.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// Tests i2c_temp_ctrl against a behavioural ADT7420 model (inside this file).
//   Case 1: chip answers at 0x4B and sends 0x0C 0x80 (25.0 °C) -> temp_raw = 400
//   Case 2: negative temperature 0xFF 0x80 (-1.0 °C)              -> temp_raw = -16
//   Case 3: chip does not answer (NACK)                          -> i2c_error = 1
//   Case 4: chip comes back                                      -> i2c_error = 0
// Protocol checks: register pointer written = 0x00, exactly 2 START (incl.
// repeated START) + 1 STOP per transaction, master ACKs MSB and NACKs LSB,
// SDA never changes while SCL is high except START/STOP.
// Run: ./sim/run.sh sim/m4_temp_led/tb_i2c_temp_ctrl.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_i2c_temp_ctrl;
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

    // ---- DUT (short quarter + poll so the sim is quick)
    wire scl_drive_low, sda_drive_low;
    wire signed [`TEMP_W-1:0] temp_raw;
    wire temp_valid, i2c_error;
    reg  slave_low = 1'b0;

    // pull-up bus: wired-AND of master and slave
    wire scl = ~scl_drive_low;
    wire sda = ~(sda_drive_low | slave_low);

    i2c_temp_ctrl #(.QUARTER(5), .POLL_MS(20)) dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .scl_drive_low(scl_drive_low), .sda_drive_low(sda_drive_low), .sda_in(sda),
        .temp_raw(temp_raw), .temp_valid(temp_valid), .i2c_error(i2c_error)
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

    initial begin
        $dumpfile("tb_i2c_temp_ctrl.vcd");
        $dumpvars(0, tb_i2c_temp_ctrl);

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // ---- Case 1: 25.0 °C
        @(posedge temp_valid);
        @(posedge clk);
        check(temp_raw == 13'sd400, "25.0 C: temp_raw == 400 (0x190)");
        check(i2c_error == 1'b0,    "25.0 C: i2c_error == 0");
        check(reg_ptr == 8'h00,     "register pointer written = 0x00");
        check(n_start == 2,         "START + repeated START = 2");
        check(n_stop == 1,          "exactly one STOP");
        check(n_mack == 1,          "master ACKs the MSB");
        check(n_mnack == 1,         "master NACKs the LSB");
        $display("  case 1: temp_raw = %0d (%0d.%04d C)", temp_raw,
                 temp_raw / 16, (temp_raw % 16) * 625);

        // ---- Case 2: -1.0 °C (sign extension)
        chip_msb = 8'hFF; chip_lsb = 8'h80;
        @(posedge temp_valid);
        @(posedge clk);
        check(temp_raw == -13'sd16, "-1.0 C: temp_raw == -16");
        $display("  case 2: temp_raw = %0d", temp_raw);

        // ---- Case 3: chip does not answer
        chip_on = 1'b0;
        wait_transaction;
        check(i2c_error == 1'b1, "NACK: i2c_error == 1");
        wait_transaction;
        check(i2c_error == 1'b1, "NACK again: i2c_error stays 1");

        // ---- Case 4: chip back, retried automatically
        chip_on = 1'b1;
        chip_msb = 8'h0D; chip_lsb = 8'h00;           // 26.0 °C = 416
        @(posedge temp_valid);
        @(posedge clk);
        check(i2c_error == 1'b0,    "recovered: i2c_error == 0");
        check(temp_raw == 13'sd416, "recovered: temp_raw == 416");

        if (errors == 0) $display("PASS: tb_i2c_temp_ctrl");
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
