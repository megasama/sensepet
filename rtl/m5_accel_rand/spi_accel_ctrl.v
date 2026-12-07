// =============================================================================
// spi_accel_ctrl.v  —  เจ้าของ: Warattaya (M5)
// -----------------------------------------------------------------------------
// SPI master สำหรับ ADXL362 (accelerometer บน Nexys A7)
//
// SPI mode 0 (CPOL=0, CPHA=0):
//   - SCLK ว่าง = 0
//   - master เปลี่ยน MOSI ตอน SCLK = 0 (ช่วงขาลง)  -> slave อ่านตอนขาขึ้น
//   - master อ่าน MISO ตอน SCLK ขาขึ้น             -> slave เปลี่ยนตอนขาลง
//   - CSN = 0 ตลอดทั้งชุดคำสั่ง (transaction) แล้วค่อยปล่อยเป็น 1
//   - SCLK = CLK_HZ / (2*HALF) ; 100 MHz / (2*50) = 1 MHz
//
// คำสั่ง ADXL362:  เขียน = 0x0A, addr, data...   อ่าน = 0x0B, addr, (ส่ง 0x00 แล้วรับ data)...
//
// ลำดับงาน (sequencer):
//   1. รอชิปเปิดเครื่อง PWRUP_MS
//   2. soft reset: เขียน 0x1F <- 0x52 แล้วรอ >= 1 ms
//   3. อ่าน DEVID (0x00) ต้องได้ 0xAD -> accel_ok = 1
//      ถ้าผิด: accel_ok = 0 รอ RETRY_MS แล้วเริ่มข้อ 2 ใหม่ (เผื่อชิปยังไม่พร้อม)
//   4. filter 0x2C <- 0x13 (±2 g, 100 Hz)
//   5. power  0x2D <- 0x02 (measurement mode)
//   6. ทุก POLL_MS (ตัวจับเวลาแยก นับตลอด): อ่าน 6 byte จาก 0x0E = X_L X_H Y_L Y_H Z_L Z_H
//      ค่า 12 บิต signed = {X_H[3:0], X_L}  (≈ 1 mg ต่อ LSB) -> accel_valid 1 cycle
//
// แยกเป็น 2 ชั้น:
//   - "byte engine"   : รับคำสั่ง start แล้วส่ง/รับ N byte ใน 1 transaction
//   - "sequencer"     : บอกว่าจะส่งอะไร ตามลำดับข้างบน
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module spi_accel_ctrl #(
    parameter integer HALF      = `CLK_HZ / (2 * `SPI_HZ),  // cycle ต่อครึ่งคาบ SCLK (= 50)
    parameter integer PWRUP_MS  = 10,   // รอชิปเปิดเครื่อง
    parameter integer RESET_MS  = 2,    // รอหลัง soft reset (นับ tick 2 ครั้ง = รอ 1..2 ms แน่นอน)
    parameter integer RETRY_MS  = 100,  // DEVID ผิด -> ลองใหม่หลังจากนี้
    parameter integer POLL_MS   = 10    // อ่าน XYZ ทุก 10 ms
) (
    input  wire                     clk,
    input  wire                     rst,
    input  wire                     tick_1khz,
    // SPI
    output reg                      sclk,
    output reg                      mosi,
    output reg                      csn,
    input  wire                     miso,
    // ผล
    output reg  signed [`ACC_W-1:0] accel_x,
    output reg  signed [`ACC_W-1:0] accel_y,
    output reg  signed [`ACC_W-1:0] accel_z,
    output reg                      accel_valid,
    output reg                      accel_ok
);
    // ------------------------------------------------------------ ค่าคงที่ ADXL362
    localparam [7:0] CMD_WRITE  = 8'h0A,
                     CMD_READ   = 8'h0B,
                     REG_DEVID  = 8'h00,
                     REG_XDATA  = 8'h0E,
                     REG_FILTER = 8'h2C,
                     REG_POWER  = 8'h2D,
                     REG_SRESET = 8'h1F,
                     VAL_SRESET = 8'h52,
                     VAL_FILTER = 8'h13,
                     VAL_POWER  = 8'h02,
                     DEVID_AD   = 8'hAD;

    // =================================================================
    // ส่วนที่ 1: byte engine
    // =================================================================
    // sequencer ตั้ง xf_cmd/xf_addr/xf_data/xf_nbytes แล้วยิง xf_start 1 cycle
    // byte ที่ส่ง: 0 = cmd, 1 = addr, 2 = data (ตอนเขียน) หรือ 0x00 (ตอนอ่าน)
    // byte ที่รับเข้ามาเลื่อนต่อท้าย rx_all (byte ล่าสุดอยู่ใน rx_all[7:0])
    reg        xf_start;
    reg [7:0]  xf_cmd, xf_addr, xf_data;
    reg [3:0]  xf_nbytes;       // จำนวน byte ทั้งหมดใน transaction (รวม cmd, addr)
    reg        xf_done;         // pulse 1 cycle เมื่อจบ transaction
    reg [63:0] rx_all;

    localparam [2:0] E_IDLE  = 3'd0,
                     E_SETUP = 3'd1,   // CSN ลงแล้ว รอครึ่งคาบก่อนขาขึ้นแรก
                     E_HIGH  = 3'd2,   // SCLK = 1
                     E_LOW   = 3'd3,   // SCLK = 0
                     E_HOLD  = 3'd4,   // จบ byte สุดท้าย ค้าง CSN อีกครึ่งคาบ
                     E_GAP   = 3'd5;   // CSN = 1 อย่างน้อยครึ่งคาบก่อนชุดถัดไป

    reg [2:0]  e_state;
    reg [6:0]  div;             // นับ 0..HALF-1
    reg [2:0]  bit_idx;         // บิตที่ 0..7 ของ byte ปัจจุบัน
    reg [3:0]  byte_idx;
    reg [7:0]  tx_sh, rx_sh;
    wire       half_done = (div == HALF - 1);

    // byte ที่ต้องส่งลำดับที่ i (ส่ง xf_* เข้าไปเป็น argument ด้วย
    // เพราะ function ใน assign จะคำนวณใหม่เฉพาะตอน argument เปลี่ยน)
    function [7:0] tx_byte(input [3:0] i, input [7:0] c, input [7:0] a, input [7:0] d);
        case (i)
            4'd0:    tx_byte = c;
            4'd1:    tx_byte = a;
            4'd2:    tx_byte = (c == CMD_WRITE) ? d : 8'h00;
            default: tx_byte = 8'h00;
        endcase
    endfunction

    wire [7:0] first_byte = tx_byte(4'd0,            xf_cmd, xf_addr, xf_data);
    wire [7:0] next_byte  = tx_byte(byte_idx + 4'd1, xf_cmd, xf_addr, xf_data);

    always @(posedge clk) begin
        if (rst) begin
            e_state  <= E_IDLE;
            sclk     <= 1'b0;
            mosi     <= 1'b0;
            csn      <= 1'b1;
            div      <= 7'd0;
            bit_idx  <= 3'd0;
            byte_idx <= 4'd0;
            tx_sh    <= 8'h00;
            rx_sh    <= 8'h00;
            rx_all   <= 64'd0;
            xf_done  <= 1'b0;
        end else begin
            xf_done <= 1'b0;
            div     <= (e_state == E_IDLE || half_done) ? 7'd0 : div + 7'd1;

            case (e_state)
                E_IDLE: if (xf_start) begin
                    csn      <= 1'b0;
                    sclk     <= 1'b0;
                    tx_sh    <= first_byte;
                    mosi     <= first_byte[7];         // บิตแรก (MSB) ต้องพร้อมก่อนขาขึ้นแรก
                    bit_idx  <= 3'd0;
                    byte_idx <= 4'd0;
                    e_state  <= E_SETUP;
                end

                E_SETUP, E_LOW: if (half_done) begin   // ---- ขาขึ้น: อ่าน MISO
                    sclk    <= 1'b1;
                    rx_sh   <= {rx_sh[6:0], miso};
                    e_state <= E_HIGH;
                end

                E_HIGH: if (half_done) begin           // ---- ขาลง: เปลี่ยน MOSI
                    sclk <= 1'b0;
                    if (bit_idx == 3'd7) begin
                        rx_all <= {rx_all[55:0], rx_sh};   // ได้ครบ 1 byte
                        if (byte_idx == xf_nbytes - 4'd1) begin
                            e_state <= E_HOLD;
                        end else begin
                            byte_idx <= byte_idx + 4'd1;
                            bit_idx  <= 3'd0;
                            tx_sh    <= next_byte;
                            mosi     <= next_byte[7];
                            e_state  <= E_LOW;
                        end
                    end else begin
                        bit_idx <= bit_idx + 3'd1;
                        tx_sh   <= {tx_sh[6:0], 1'b0};
                        mosi    <= tx_sh[6];
                        e_state <= E_LOW;
                    end
                end

                E_HOLD: if (half_done) begin
                    csn     <= 1'b1;
                    mosi    <= 1'b0;
                    e_state <= E_GAP;
                end

                E_GAP: if (half_done) begin
                    xf_done <= 1'b1;
                    e_state <= E_IDLE;
                end

                default: e_state <= E_IDLE;
            endcase
        end
    end

    // =================================================================
    // ส่วนที่ 2: sequencer
    // =================================================================
    localparam [3:0] Q_PWRUP      = 4'd0,
                     Q_SRESET     = 4'd1,
                     Q_SRESET_W   = 4'd2,
                     Q_DEVID      = 4'd3,
                     Q_DEVID_W    = 4'd4,
                     Q_RETRY_WAIT = 4'd5,
                     Q_FILTER     = 4'd6,
                     Q_FILTER_W   = 4'd7,
                     Q_POWER      = 4'd8,
                     Q_POWER_W    = 4'd9,
                     Q_POLL_WAIT  = 4'd10,
                     Q_XYZ        = 4'd11,
                     Q_XYZ_W      = 4'd12,
                     Q_WAIT_MS    = 4'd13;   // รอหลัง soft reset

    reg [3:0] q_state;
    reg [7:0] ms_cnt;        // ตัวนับ ms ใช้ร่วมกันทุกขั้นที่ต้องรอ (ช่วง init)

    // ตัวจับเวลาอ่าน XYZ: นับ tick ตลอดเวลาแยกจาก FSM
    // -> ได้คาบ 10 ms พอดีเสมอ ไม่ขึ้นกับว่า transaction ใช้เวลานานแค่ไหน
    reg [7:0] poll_cnt;
    reg       poll_due;      // ถึงเวลาอ่านรอบใหม่แล้ว (รอ FSM มารับ)

    // ช่วยตั้งค่า transaction (เขียนเป็น task ให้อ่านง่าย)
    task start_write(input [7:0] addr, input [7:0] data);
        begin
            xf_cmd <= CMD_WRITE; xf_addr <= addr; xf_data <= data;
            xf_nbytes <= 4'd3;   xf_start <= 1'b1;
        end
    endtask
    task start_read(input [7:0] addr, input [3:0] nbytes);
        begin
            xf_cmd <= CMD_READ; xf_addr <= addr; xf_data <= 8'h00;
            xf_nbytes <= nbytes; xf_start <= 1'b1;
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            q_state     <= Q_PWRUP;
            ms_cnt      <= 8'd0;
            xf_start    <= 1'b0;
            xf_cmd      <= 8'h00; xf_addr <= 8'h00; xf_data <= 8'h00;
            xf_nbytes   <= 4'd0;
            accel_x     <= {`ACC_W{1'b0}};
            accel_y     <= {`ACC_W{1'b0}};
            accel_z     <= {`ACC_W{1'b0}};
            accel_valid <= 1'b0;
            accel_ok    <= 1'b0;
            poll_cnt    <= 8'd0;
            poll_due    <= 1'b0;
        end else begin
            xf_start    <= 1'b0;
            accel_valid <= 1'b0;

            if (tick_1khz) begin
                if (poll_cnt == POLL_MS - 1) begin poll_cnt <= 8'd0; poll_due <= 1'b1; end
                else poll_cnt <= poll_cnt + 8'd1;
            end

            case (q_state)
                Q_PWRUP: if (tick_1khz) begin
                    if (ms_cnt == PWRUP_MS - 1) begin ms_cnt <= 8'd0; q_state <= Q_SRESET; end
                    else ms_cnt <= ms_cnt + 8'd1;
                end

                Q_SRESET: begin
                    start_write(REG_SRESET, VAL_SRESET);
                    q_state <= Q_SRESET_W;
                end
                Q_SRESET_W: if (xf_done) begin ms_cnt <= 8'd0; q_state <= Q_WAIT_MS; end

                Q_WAIT_MS: if (tick_1khz) begin
                    if (ms_cnt == RESET_MS - 1) begin ms_cnt <= 8'd0; q_state <= Q_DEVID; end
                    else ms_cnt <= ms_cnt + 8'd1;
                end

                Q_DEVID: begin
                    start_read(REG_DEVID, 4'd3);           // 0x0B, 0x00, [DEVID]
                    q_state <= Q_DEVID_W;
                end
                Q_DEVID_W: if (xf_done) begin
                    if (rx_all[7:0] == DEVID_AD) begin
                        accel_ok <= 1'b1;
                        q_state  <= Q_FILTER;
                    end else begin
                        accel_ok <= 1'b0;
                        ms_cnt   <= 8'd0;
                        q_state  <= Q_RETRY_WAIT;
                    end
                end

                Q_RETRY_WAIT: if (tick_1khz) begin
                    if (ms_cnt == RETRY_MS - 1) begin ms_cnt <= 8'd0; q_state <= Q_SRESET; end
                    else ms_cnt <= ms_cnt + 8'd1;
                end

                Q_FILTER: begin
                    start_write(REG_FILTER, VAL_FILTER);
                    q_state <= Q_FILTER_W;
                end
                Q_FILTER_W: if (xf_done) q_state <= Q_POWER;

                Q_POWER: begin
                    start_write(REG_POWER, VAL_POWER);
                    q_state <= Q_POWER_W;
                end
                Q_POWER_W: if (xf_done) begin
                    poll_due <= 1'b0;                       // ทิ้งรอบที่ค้างตอน init ให้รอบแรกตรงจังหวะ
                    q_state  <= Q_POLL_WAIT;
                end

                Q_POLL_WAIT: if (poll_due) q_state <= Q_XYZ;

                Q_XYZ: begin
                    start_read(REG_XDATA, 4'd8);           // 0x0B, 0x0E, + 6 byte
                    poll_due <= 1'b0;                       // รับงานรอบนี้แล้ว
                    q_state  <= Q_XYZ_W;
                end
                Q_XYZ_W: if (xf_done) begin
                    // rx_all[47:0] = X_L X_H Y_L Y_H Z_L Z_H (Z_H อยู่ท้ายสุด = บิตต่ำสุด)
                    accel_x     <= {rx_all[35:32], rx_all[47:40]};   // {X_H[3:0], X_L}
                    accel_y     <= {rx_all[19:16], rx_all[31:24]};   // {Y_H[3:0], Y_L}
                    accel_z     <= {rx_all[3:0],   rx_all[15:8]};    // {Z_H[3:0], Z_L}
                    accel_valid <= 1'b1;
                    q_state     <= Q_POLL_WAIT;
                end

                default: q_state <= Q_PWRUP;
            endcase
        end
    end
endmodule

`default_nettype wire
