// =============================================================================
// icu_expr_gen_stub.v  —  icu_expr_gen ปลอม (โค้ดกลาง)  ใช้ทดสอบก่อนที่ M5 จะเสร็จ
// -----------------------------------------------------------------------------
// เปิดใช้: เอา // ออกหน้า `define STUB_ICU_EXPR ใน sensepet_config.vh
// ทุกครั้งที่ gen_start = 1 จะได้โจทย์ถัดไปจาก 4 ข้อตายตัว (วนซ้ำ):
//   ข้อ 0:  SW3                  = 1
//   ข้อ 1:  SW3 AND SW7          = 1
//   ข้อ 2:  SW0 OR SW15          = 0
//   ข้อ 3:  (SW1 XOR SW2) AND SW9 = 1
// expr_ready ขึ้น 1 cycle หลัง gen_start
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module icu_expr_gen_stub (
    input  wire              clk,
    input  wire              rst,
    input  wire              gen_start,
    output reg               expr_ready,
    output reg  [1:0]        expr_nvars,
    output reg  [`VAR_W-1:0] expr_v0,
    output reg  [`VAR_W-1:0] expr_v1,
    output reg  [`VAR_W-1:0] expr_v2,
    output reg  [`OP_W-1:0]  expr_op1,
    output reg  [`OP_W-1:0]  expr_op2,
    output reg               expr_target,
    output wire [15:0]       rnd
);
    reg [1:0] idx;
    assign rnd = 16'hACE1;

    always @(posedge clk) begin
        if (rst) begin
            idx         <= 2'd0;
            expr_ready  <= 1'b0;
            expr_nvars  <= 2'd1;
            expr_v0     <= 4'd0;
            expr_v1     <= 4'd0;
            expr_v2     <= 4'd0;
            expr_op1    <= `OP_AND;
            expr_op2    <= `OP_AND;
            expr_target <= 1'b1;
        end else begin
            expr_ready <= 1'b0;
            if (gen_start) begin
                expr_ready <= 1'b1;
                idx        <= idx + 2'd1;
                case (idx)
                    2'd0: begin expr_nvars <= 2'd1; expr_v0 <= 4'd3; expr_v1 <= 4'd0;  expr_v2 <= 4'd0;
                                expr_op1 <= `OP_AND; expr_op2 <= `OP_AND; expr_target <= 1'b1; end
                    2'd1: begin expr_nvars <= 2'd2; expr_v0 <= 4'd3; expr_v1 <= 4'd7;  expr_v2 <= 4'd0;
                                expr_op1 <= `OP_AND; expr_op2 <= `OP_AND; expr_target <= 1'b1; end
                    2'd2: begin expr_nvars <= 2'd2; expr_v0 <= 4'd0; expr_v1 <= 4'd15; expr_v2 <= 4'd0;
                                expr_op1 <= `OP_OR;  expr_op2 <= `OP_AND; expr_target <= 1'b0; end
                    2'd3: begin expr_nvars <= 2'd3; expr_v0 <= 4'd1; expr_v1 <= 4'd2;  expr_v2 <= 4'd9;
                                expr_op1 <= `OP_XOR; expr_op2 <= `OP_AND; expr_target <= 1'b1; end
                endcase
            end
        end
    end
endmodule

`default_nettype wire
