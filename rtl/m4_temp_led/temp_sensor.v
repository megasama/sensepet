// =============================================================================
// temp_sensor.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// อ่าน ADT7420 ทาง I2C (address `ADT7420_ADDR, ~100 kHz) ทุก `TEMP_POLL_MS ms
// แล้วจัดระดับ Normal / Warm / Hot เทียบกับ baseline
// ภายในแนะนำให้แยกเป็น:
//   i2c_temp_ctrl.v    : คุยกับชิป ได้ temp_raw + temp_valid
//   temp_classifier.v  : ทำ baseline + temp_level (มี hysteresis)
//
// I2C เป็น open-drain: โมดูลนี้ "ห้าม" ขับ 1 เอง
//   scl_drive_low = 1 -> top ดึงสาย SCL ลง 0 ; = 0 -> ปล่อย (pull-up ดึงขึ้นเป็น 1)
//   sda_drive_low เหมือนกัน ; อ่านค่าจริงของสาย SDA จาก sda_in
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module temp_sensor (
    input  wire                     clk,
    input  wire                     rst,
    input  wire                     tick_1khz,
    // I2C
    output wire                     scl_drive_low,
    output wire                     sda_drive_low,
    input  wire                     sda_in,
    // ผลลัพธ์
    output wire signed [`TEMP_W-1:0] temp_raw,       // 1 LSB = 1/16 °C
    output wire                     temp_valid,      // pulse เมื่อได้ค่าใหม่
    output wire signed [`TEMP_W-1:0] temp_baseline,
    output wire                     baseline_ready,  // level: baseline พร้อมแล้ว
    output wire [`TLVL_W-1:0]       temp_level,      // `TEMP_NORMAL / WARM / HOT
    output wire                     i2c_error        // level: ชิปไม่ตอบ (NACK)
);
    // TODO (Varakron): เขียนจริงแทนบรรทัดข้างล่าง
    assign scl_drive_low  = 1'b0;
    assign sda_drive_low  = 1'b0;
    assign temp_raw       = {`TEMP_W{1'b0}};
    assign temp_valid     = 1'b0;
    assign temp_baseline  = {`TEMP_W{1'b0}};
    assign baseline_ready = 1'b0;
    assign temp_level     = `TEMP_NORMAL;
    assign i2c_error      = 1'b0;
endmodule

`default_nettype wire
