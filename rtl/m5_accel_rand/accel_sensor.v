// =============================================================================
// accel_sensor.v  —  เจ้าของ: Warattaya (M5)
// -----------------------------------------------------------------------------
// อ่าน ADXL362 ทาง SPI (mode 0, ~`SPI_HZ Hz) แล้วจัดระดับการเขย่า
// ภายในแนะนำให้แยกเป็น:
//   spi_accel_ctrl.v   : init ชิป (soft reset, filter, measurement mode),
//                        อ่าน DEVID, อ่าน X/Y/Z ทุก 10 ms -> accel_* + accel_valid
//   shake_classifier.v : mag = |dx|+|dy|+|dz| เทียบ sample ก่อนหน้า
//                        หาค่าสูงสุดในช่วงสั้นๆ แล้วเทียบ `SHAKE_TH1/2/3
//                        ส่ง shake_event 1 cycle ไม่เกิน 1 ครั้งต่อ `SHAKE_COOLDOWN_MS
//
// shake_level / shake_amt ต้องถูกต้องในรอบเดียวกับ shake_event และค้างไว้จนกว่าจะมี event ใหม่
// shake_amt = จำนวน Happiness ที่จะบวกสำหรับ Level 2 (`SHAKE_AMT_MIN..MAX ตามแรง), Level อื่น = 0
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module accel_sensor (
    input  wire                     clk,
    input  wire                     rst,
    input  wire                     tick_1khz,
    // SPI
    output wire                     acl_sclk,
    output wire                     acl_mosi,
    output wire                     acl_csn,
    input  wire                     acl_miso,
    // ค่าดิบ
    output wire signed [`ACC_W-1:0] accel_x,
    output wire signed [`ACC_W-1:0] accel_y,
    output wire signed [`ACC_W-1:0] accel_z,
    output wire                     accel_valid,  // pulse เมื่ออ่านครบ X Y Z ชุดใหม่
    output wire                     accel_ok,     // level: อ่าน DEVID ได้ 0xAD แล้ว
    // ผลการจัดระดับ
    output wire [`ACC_W-1:0]        shake_mag,    // ค่าแรงล่าสุด (ไว้ดู debug/จูน threshold)
    output wire                     shake_event,
    output wire [`SHAKE_W-1:0]      shake_level,
    output wire [6:0]               shake_amt
);
    // TODO (Warattaya): เขียนจริงแทนบรรทัดข้างล่าง
    assign acl_sclk    = 1'b0;
    assign acl_mosi    = 1'b0;
    assign acl_csn     = 1'b1;
    assign accel_x     = {`ACC_W{1'b0}};
    assign accel_y     = {`ACC_W{1'b0}};
    assign accel_z     = {`ACC_W{1'b0}};
    assign accel_valid = 1'b0;
    assign accel_ok    = 1'b0;
    assign shake_mag   = {`ACC_W{1'b0}};
    assign shake_event = 1'b0;
    assign shake_level = `SHAKE_NONE;
    assign shake_amt   = 7'd0;
endmodule

`default_nettype wire
