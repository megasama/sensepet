// =============================================================================
// i2c_temp_ctrl.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// I2C master (~100 kHz) for the on-board ADT7420 temperature sensor.
// Every POLL_MS ms (counted with tick_1khz) it runs one read transaction:
//
//   START, 0x96 (addr 0x4B + W), ACK, 0x00 (temp register), ACK,
//   REPEATED START, 0x97 (addr 0x4B + R), ACK,
//   read MSB, master ACK, read LSB, master NACK, STOP
//
// Result: temp_raw = {MSB, LSB} >>> 3  (13-bit signed, 1 LSB = 1/16 °C)
//         temp_valid = 1-cycle pulse when a new value is ready
//         i2c_error  = level, 1 if the last transaction got a NACK
//                      (retried automatically on the next poll)
//
// Bit timing: one SCL period = 4 quarters of QUARTER clock cycles.
//   q0: SCL low  (SDA may change here only)
//   q1: SCL high
//   q2: SCL high (SDA sampled at the q1 -> q2 boundary, middle of SCL high)
//   q3: SCL low
// 100 MHz / (4 * 250) = 100 kHz.
//
// Open-drain: this module never drives 1. *_drive_low = 1 pulls the line to 0,
// *_drive_low = 0 releases it (board pull-up makes it 1).
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module i2c_temp_ctrl #(
    parameter integer QUARTER = `CLK_HZ / (4 * `I2C_HZ),  // 250 @ 100 MHz
    parameter integer POLL_MS = `TEMP_POLL_MS               // 250 ms
)(
    input  wire                      clk,
    input  wire                      rst,
    input  wire                      tick_1khz,
    output reg                       scl_drive_low,
    output reg                       sda_drive_low,
    input  wire                      sda_in,
    output reg  signed [`TEMP_W-1:0] temp_raw,
    output reg                       temp_valid,
    output reg                       i2c_error
);
    localparam [7:0] ADDR_W   = {`ADT7420_ADDR, 1'b0};  // 0x96
    localparam [7:0] ADDR_R   = {`ADT7420_ADDR, 1'b1};  // 0x97
    localparam [7:0] REG_TEMP = 8'h00;

    // bus element being sent
    localparam [2:0] S_IDLE   = 3'd0,
                     S_START  = 3'd1,
                     S_RSTART = 3'd2,
                     S_BIT    = 3'd3,   // 8 data bits + 1 ACK bit
                     S_STOP   = 3'd4;

    // which byte of the transaction we are in (valid while S_BIT)
    localparam [2:0] B_ADDR_W = 3'd0,
                     B_REG    = 3'd1,
                     B_ADDR_R = 3'd2,
                     B_MSB    = 3'd3,
                     B_LSB    = 3'd4;

    reg [2:0]  state;
    reg [2:0]  byte_sel;
    reg [3:0]  bitn;        // 0..7 data, 8 = ACK slot
    reg [1:0]  q;           // quarter inside the current bit
    reg [15:0] qcnt;
    reg [15:0] poll_cnt;
    reg [7:0]  rx;
    reg [7:0]  msb;
    reg        sampled;     // SDA sampled in the middle of SCL high
    reg        err;         // NACK seen in this transaction

    wire q_end = (qcnt == QUARTER - 1);
    wire is_read_byte = (byte_sel == B_MSB) || (byte_sel == B_LSB);

    reg [7:0] tx_byte;
    always @(*) begin
        case (byte_sel)
            B_ADDR_W: tx_byte = ADDR_W;
            B_REG:    tx_byte = REG_TEMP;
            B_ADDR_R: tx_byte = ADDR_R;
            default:  tx_byte = 8'hFF;      // read bytes: keep SDA released
        endcase
    end

    // ---- desired line levels for the current (state, quarter); 1 = released
    reg scl_hi, sda_hi;
    always @(*) begin
        scl_hi = 1'b1;
        sda_hi = 1'b1;
        case (state)
            S_START: begin           // SDA falls while SCL is high
                scl_hi = (q != 2'd3);
                sda_hi = (q <= 2'd1);
            end
            S_RSTART: begin          // release SDA with SCL low, raise SCL, then SDA falls
                scl_hi = (q == 2'd1) || (q == 2'd2);
                sda_hi = (q <= 2'd1);
            end
            S_BIT: begin
                scl_hi = (q == 2'd1) || (q == 2'd2);
                if (bitn < 4'd8)
                    sda_hi = is_read_byte ? 1'b1 : tx_byte[3'd7 - bitn[2:0]];
                else // ACK slot: slave ACKs written bytes; master ACKs MSB, NACKs LSB
                    sda_hi = (byte_sel == B_MSB) ? 1'b0 : 1'b1;
            end
            S_STOP: begin            // SDA rises while SCL is high
                scl_hi = (q != 2'd0);
                sda_hi = (q >= 2'd2);
            end
            default: ;               // idle: both released
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            state         <= S_IDLE;
            byte_sel      <= B_ADDR_W;
            bitn          <= 4'd0;
            q             <= 2'd0;
            qcnt          <= 16'd0;
            poll_cnt      <= 16'd0;
            rx            <= 8'd0;
            msb           <= 8'd0;
            sampled       <= 1'b1;
            err           <= 1'b0;
            scl_drive_low <= 1'b0;
            sda_drive_low <= 1'b0;
            temp_raw      <= {`TEMP_W{1'b0}};
            temp_valid    <= 1'b0;
            i2c_error     <= 1'b0;
        end else begin
            temp_valid    <= 1'b0;
            scl_drive_low <= ~scl_hi;
            sda_drive_low <= ~sda_hi;

            // ---- poll timer (also gives the chip its 240 ms first conversion)
            if (tick_1khz && poll_cnt != POLL_MS - 1)
                poll_cnt <= poll_cnt + 16'd1;

            if (state == S_IDLE) begin
                qcnt <= 16'd0;
                q    <= 2'd0;
                if (poll_cnt == POLL_MS - 1) begin
                    poll_cnt <= 16'd0;
                    state    <= S_START;
                    err      <= 1'b0;
                end
            end else begin
                qcnt <= q_end ? 16'd0 : qcnt + 16'd1;

                if (q_end) begin
                    q <= q + 2'd1;
                    if (q == 2'd1) sampled <= sda_in;   // middle of SCL high

                    if (q == 2'd3) begin               // end of this element
                        case (state)
                            S_START: begin
                                state    <= S_BIT;
                                byte_sel <= B_ADDR_W;
                                bitn     <= 4'd0;
                            end
                            S_RSTART: begin
                                state    <= S_BIT;
                                byte_sel <= B_ADDR_R;
                                bitn     <= 4'd0;
                            end
                            S_BIT: begin
                                if (bitn < 4'd8) begin
                                    if (is_read_byte) rx <= {rx[6:0], sampled};
                                    bitn <= bitn + 4'd1;
                                end else begin
                                    bitn <= 4'd0;
                                    if (!is_read_byte && sampled) begin
                                        err   <= 1'b1;          // NACK from the chip
                                        state <= S_STOP;
                                    end else begin
                                        case (byte_sel)
                                            B_ADDR_W: byte_sel <= B_REG;
                                            B_REG:    state    <= S_RSTART;
                                            B_ADDR_R: byte_sel <= B_MSB;
                                            B_MSB: begin
                                                msb      <= rx;
                                                byte_sel <= B_LSB;
                                            end
                                            default: state <= S_STOP; // after LSB
                                        endcase
                                    end
                                end
                            end
                            S_STOP: begin
                                state     <= S_IDLE;
                                i2c_error <= err;
                                if (!err) begin
                                    temp_raw   <= $signed({msb, rx}) >>> 3;
                                    temp_valid <= 1'b1;
                                end
                            end
                            default: state <= S_IDLE;
                        endcase
                    end
                end
            end
        end
    end
endmodule

`default_nettype wire
