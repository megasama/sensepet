// =============================================================================
// shake_classifier.v  —  เจ้าของ: Warattaya (M5)
// -----------------------------------------------------------------------------
// เปลี่ยนค่า X/Y/Z ที่อ่านทุก 10 ms เป็น "การเขย่า 1 ครั้ง" พร้อมระดับ
//
// 1) ทุก sample ใหม่ (accel_valid):
//      mag = |x - x_prev| + |y - y_prev| + |z - z_prev|
//      -> ดู "การเปลี่ยนแปลง" ไม่ใช่ค่าดิบ เพราะแรงโน้มถ่วงทำให้แกนหนึ่งค้างที่ ~1000 mg ตลอด
//      -> sample แรกหลัง reset ไม่มี prev ให้เทียบ จึงข้าม (กันเกิด event มั่วตอนเปิดเครื่อง)
//      -> ใช้ตัวแปรกว้าง 15 บิต เพราะผลรวม 3 แกนอาจเกิน 4095 (ไม่ให้ล้น)
// 2) เก็บค่าสูงสุด (peak) ในหน้าต่าง WINDOW sample (10 sample = 100 ms)
// 3) จบหน้าต่าง: ถ้าพ้นช่วง cooldown และ peak >= TH1 -> ส่ง shake_event 1 cycle
//      peak >= TH3 -> Level 3 ; >= TH2 -> Level 2 ; >= TH1 -> Level 1 ; ต่ำกว่า TH1 = ไม่ส่ง (กันโต๊ะสั่น)
//      แล้วเริ่ม cooldown SHAKE_COOLDOWN_MS (นับด้วย tick_1khz)
// 4) shake_amt (Level 2 เท่านั้น) = 5..20 ตามแรง:
//      diff = peak - TH2  (0..799 ถ้าใช้ค่าเริ่มต้น)
//      amt  = 5 + diff/64 + diff/256   (≈ diff/51 ใช้ shift แทนการหาร)
//      -> diff = 0 ได้ 5, diff = 799 ได้ 19, ถ้าเกิน 20 ให้ตัดที่ 20
// 5) shake_level / shake_amt ค้างค่าไว้จนกว่าจะมี event ใหม่
// 6) shake_mag = peak ของหน้าต่างล่าสุด (ตัดที่ 4095) อัปเดตทุก 100 ms ไว้ดูบน 7-seg ตอนจูน
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module shake_classifier #(
    parameter integer WINDOW = 10                  // จำนวน sample ต่อหน้าต่าง
) (
    input  wire                     clk,
    input  wire                     rst,
    input  wire                     tick_1khz,
    input  wire signed [`ACC_W-1:0] accel_x,
    input  wire signed [`ACC_W-1:0] accel_y,
    input  wire signed [`ACC_W-1:0] accel_z,
    input  wire                     accel_valid,
    output reg  [`ACC_W-1:0]        shake_mag,
    output reg                      shake_event,
    output reg  [`SHAKE_W-1:0]      shake_level,
    output reg  [6:0]               shake_amt
);
    // ------------------------------------------------------------ คำนวณ mag (combinational)
    reg signed [`ACC_W-1:0] px, py, pz;      // sample ก่อนหน้า
    reg                     have_prev;

    // ต่อบิต sign เพิ่ม 1 บิตก่อนลบ กันล้น (12 บิต - 12 บิต ต้องใช้ 13 บิต)
    wire signed [`ACC_W:0] dx = {accel_x[`ACC_W-1], accel_x} - {px[`ACC_W-1], px};
    wire signed [`ACC_W:0] dy = {accel_y[`ACC_W-1], accel_y} - {py[`ACC_W-1], py};
    wire signed [`ACC_W:0] dz = {accel_z[`ACC_W-1], accel_z} - {pz[`ACC_W-1], pz};

    wire [`ACC_W:0] ax = dx[`ACC_W] ? -dx : dx;   // ค่าสัมบูรณ์
    wire [`ACC_W:0] ay = dy[`ACC_W] ? -dy : dy;
    wire [`ACC_W:0] az = dz[`ACC_W] ? -dz : dz;

    wire [14:0] mag = ax + ay + az;               // กว้างพอ (สูงสุด 3 x 4095 = 12285)

    // ------------------------------------------------------------ หน้าต่าง + cooldown
    reg  [14:0] peak;
    reg  [7:0]  win_cnt;
    reg  [9:0]  cool_cnt;                         // นับถอยหลังเป็น ms

    wire [14:0] peak_now = (mag > peak) ? mag : peak;   // peak รวม sample ปัจจุบัน
    wire        win_end  = (win_cnt == WINDOW - 1);

    // คำนวณ shake_amt ของ Level 2
    wire [14:0] diff2   = peak_now - `SHAKE_TH2;
    wire [14:0] amt_raw = `SHAKE_AMT_MIN + (diff2 >> 6) + (diff2 >> 8);
    wire [6:0]  amt_l2  = (amt_raw > `SHAKE_AMT_MAX) ? `SHAKE_AMT_MAX : amt_raw[6:0];

    always @(posedge clk) begin
        if (rst) begin
            px <= 0; py <= 0; pz <= 0;
            have_prev   <= 1'b0;
            peak        <= 15'd0;
            win_cnt     <= 8'd0;
            cool_cnt    <= 10'd0;
            shake_mag   <= {`ACC_W{1'b0}};
            shake_event <= 1'b0;
            shake_level <= `SHAKE_NONE;
            shake_amt   <= 7'd0;
        end else begin
            shake_event <= 1'b0;

            // cooldown นับลงทุก 1 ms
            if (tick_1khz && cool_cnt != 0) cool_cnt <= cool_cnt - 10'd1;

            if (accel_valid) begin
                px <= accel_x; py <= accel_y; pz <= accel_z;
                have_prev <= 1'b1;

                if (have_prev) begin
                    if (win_end) begin
                        // ---- จบหน้าต่าง
                        shake_mag <= (peak_now > 15'd4095) ? 12'd4095 : peak_now[`ACC_W-1:0];
                        peak      <= 15'd0;
                        win_cnt   <= 8'd0;

                        if (cool_cnt == 0 && peak_now >= `SHAKE_TH1) begin
                            shake_event <= 1'b1;
                            cool_cnt    <= `SHAKE_COOLDOWN_MS;
                            if (peak_now >= `SHAKE_TH3) begin
                                shake_level <= `SHAKE_L3;
                                shake_amt   <= 7'd0;
                            end else if (peak_now >= `SHAKE_TH2) begin
                                shake_level <= `SHAKE_L2;
                                shake_amt   <= amt_l2;
                            end else begin
                                shake_level <= `SHAKE_L1;
                                shake_amt   <= 7'd0;
                            end
                        end
                    end else begin
                        peak    <= peak_now;
                        win_cnt <= win_cnt + 8'd1;
                    end
                end
            end
        end
    end
endmodule

`default_nettype wire
