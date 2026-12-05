// =============================================================================
// clock_tick_gen.v  —  สร้างสัญญาณ tick ทั้งหมดของระบบ  (โค้ดกลาง)
// -----------------------------------------------------------------------------
// ทุก output ที่ลงท้าย _tick / _ce สูงแค่ 1 cycle ของ clk (100 MHz) แล้วกลับเป็น 0
// ใช้เป็น enable:  always @(posedge clk) if (tick_1hz) ...
// ห้ามเอาไปใส่ใน posedge ของ always (ห้ามใช้เป็น clock)
//
// pix_ce     : 25 MHz  (ทุก 4 cycle) สำหรับ VGA 640x480
// tick_1khz  : 1 ms
// tick_10hz  : 100 ms  (ใช้นับเวลา animation / dizzy)
// tick_1hz   : 1 s เวลาจริง (นับถอยหลัง ICU)
// game_tick  : 1 s ปกติ, เร็วขึ้น FAST_MULT เท่าเมื่อ fast_mode = 1
// blink      : level สี่เหลี่ยม 2 Hz (สูง 250 ms / ต่ำ 250 ms) สำหรับไฟกะพริบ
//
// ใน testbench ลด CLK_HZ ได้ (เช่น 10_000) เพื่อให้ sim เร็ว
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module clock_tick_gen #(
    parameter integer CLK_HZ    = 100_000_000,
    parameter integer FAST_MULT = 20
) (
    input  wire clk,
    input  wire rst,
    input  wire fast_mode,
    output reg  pix_ce,
    output reg  tick_1khz,
    output reg  tick_10hz,
    output reg  tick_1hz,
    output reg  game_tick,
    output reg  blink
);
    localparam integer DIV_1KHZ  = (CLK_HZ / 1000 > 0) ? CLK_HZ / 1000 : 1;
    localparam integer FAST_MS   = (1000 / FAST_MULT > 0) ? 1000 / FAST_MULT : 1;

    reg [1:0]  pix_cnt;
    reg [31:0] khz_cnt;
    reg [6:0]  ms_cnt;      // 0..99  -> 10 Hz
    reg [3:0]  tenth_cnt;   // 0..9   -> 1 Hz
    reg [9:0]  game_cnt;    // นับ ms สำหรับ game_tick
    reg [7:0]  blink_cnt;   // 0..249 ms

    always @(posedge clk) begin
        if (rst) begin
            pix_cnt   <= 2'd0;
            khz_cnt   <= 32'd0;
            ms_cnt    <= 7'd0;
            tenth_cnt <= 4'd0;
            game_cnt  <= 10'd0;
            blink_cnt <= 8'd0;
            pix_ce    <= 1'b0;
            tick_1khz <= 1'b0;
            tick_10hz <= 1'b0;
            tick_1hz  <= 1'b0;
            game_tick <= 1'b0;
            blink     <= 1'b0;
        end else begin
            // ---- 25 MHz pixel enable
            pix_cnt <= pix_cnt + 2'd1;
            pix_ce  <= (pix_cnt == 2'd3);

            // ---- ค่าเริ่มต้นของ tick = 0 (ยกเว้นรอบที่ถึงเวลา)
            tick_1khz <= 1'b0;
            tick_10hz <= 1'b0;
            tick_1hz  <= 1'b0;
            game_tick <= 1'b0;

            // ---- 1 kHz
            if (khz_cnt >= DIV_1KHZ - 1) begin
                khz_cnt   <= 32'd0;
                tick_1khz <= 1'b1;
            end else begin
                khz_cnt <= khz_cnt + 32'd1;
            end

            if (tick_1khz) begin
                // ---- 10 Hz และ 1 Hz
                if (ms_cnt == 7'd99) begin
                    ms_cnt    <= 7'd0;
                    tick_10hz <= 1'b1;
                    if (tenth_cnt == 4'd9) begin
                        tenth_cnt <= 4'd0;
                        tick_1hz  <= 1'b1;
                    end else begin
                        tenth_cnt <= tenth_cnt + 4'd1;
                    end
                end else begin
                    ms_cnt <= ms_cnt + 7'd1;
                end

                // ---- game tick (ปกติ 1000 ms, เร็ว 1000/FAST_MULT ms)
                if (game_cnt >= (fast_mode ? FAST_MS - 1 : 999)) begin
                    game_cnt  <= 10'd0;
                    game_tick <= 1'b1;
                end else begin
                    game_cnt <= game_cnt + 10'd1;
                end

                // ---- blink 2 Hz
                if (blink_cnt == 8'd249) begin
                    blink_cnt <= 8'd0;
                    blink     <= ~blink;
                end else begin
                    blink_cnt <= blink_cnt + 8'd1;
                end
            end
        end
    end
endmodule

`default_nettype wire
