// =============================================================================
// icu_expr_gen.v  —  เจ้าของ: Warattaya (M5)
// -----------------------------------------------------------------------------
// สุ่มโจทย์ตรรกะสำหรับ ICU ด้วย LFSR 16 บิต (แนะนำแยกไฟล์ lfsr16.v)
//   - LFSR เดินทุก cycle ตลอดเวลา (สุ่มจากจังหวะที่ผู้เล่นกด)
//   - gen_start (pulse จาก M1) -> สร้างโจทย์ใหม่ แล้วส่ง expr_ready 1 cycle
//   - ทุก output ต้องค้างค่าไว้จนกว่าจะมี gen_start ครั้งถัดไป
//
// รูปแบบโจทย์:
//   expr_nvars = 1..3 (จำนวนสวิตช์)  ; ห้ามเป็น 0
//   expr_v0/v1/v2 = เลขสวิตช์ 0..15 และต้องไม่ซ้ำกัน (ตัวที่ไม่ใช้ให้เป็น 0)
//   expr_op1/op2  = `OP_AND / `OP_OR / `OP_XOR (ห้ามเป็น 2'd3 ; ตัวที่ไม่ใช้ = `OP_AND)
//   expr_target   = คำตอบที่ต้องการ 0 หรือ 1
//   ค่า = n1: v0 ; n2: (v0 op1 v1) ; n3: ((v0 op1 v1) op2 v2)
//   rnd           = ค่า LFSR ปัจจุบัน เผื่อ M1 อยากใช้สุ่มอย่างอื่น
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module icu_expr_gen (
    input  wire              clk,
    input  wire              rst,
    input  wire              gen_start,
    output wire              expr_ready,
    output wire [1:0]        expr_nvars,
    output wire [`VAR_W-1:0] expr_v0,
    output wire [`VAR_W-1:0] expr_v1,
    output wire [`VAR_W-1:0] expr_v2,
    output wire [`OP_W-1:0]  expr_op1,
    output wire [`OP_W-1:0]  expr_op2,
    output wire              expr_target,
    output wire [15:0]       rnd
);
    // TODO (Warattaya): เขียนจริงแทนบรรทัดข้างล่าง
    assign expr_ready  = 1'b0;
    assign expr_nvars  = 2'd1;
    assign expr_v0     = 4'd0;
    assign expr_v1     = 4'd0;
    assign expr_v2     = 4'd0;
    assign expr_op1    = `OP_AND;
    assign expr_op2    = `OP_AND;
    assign expr_target = 1'b1;
    assign rnd         = 16'h0000;
endmodule

`default_nettype wire
