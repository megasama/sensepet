// =============================================================================
// icu_expr_gen.v  —  เจ้าของ: Warattaya (M5)
// -----------------------------------------------------------------------------
// สุ่มโจทย์ตรรกะสำหรับ ICU ด้วย LFSR 16 บิต (lfsr16.v)
//   - LFSR เดินทุก cycle ตลอดเวลา (สุ่มจากจังหวะที่ผู้เล่นกด)
//   - gen_start (pulse จาก M1) -> สร้างโจทย์ใหม่ แล้วส่ง expr_ready 1 cycle
//   - ทุก output ต้องค้างค่าไว้จนกว่าจะมี gen_start ครั้งถัดไป
//
// รูปแบบโจทย์:
//   expr_nvars = 1..3 (จำนวนสวิตช์)  ; ห้ามเป็น 0
//   expr_v0/v1/v2 = เลขสวิตช์ 0..15 และต้องไม่ซ้ำกัน (ตัวที่ไม่ใช้ให้เป็น 0)
//   expr_op1/op2  = `OP_AND / `OP_OR / `OP_XOR (ห้ามเป็น 2'd3 ; ตัวที่ไม่ใช้ = `OP_AND)
//                   ** ทีมตกลงใช้แค่ AND / OR เพื่อให้คิดคำตอบได้เร็วตอน demo (ไม่สุ่ม XOR) **
//   expr_target   = คำตอบที่ต้องการ 0 หรือ 1
//   ค่า = n1: v0 ; n2: (v0 op1 v1) ; n3: ((v0 op1 v1) op2 v2)
//   rnd           = ค่า LFSR ปัจจุบัน เผื่อ M1 อยากใช้สุ่มอย่างอื่น
//
// [สัญญา] ห้ามเปลี่ยนชื่อ/ความกว้างพอร์ต
// -----------------------------------------------------------------------------
// วิธีทำงานภายใน (FSM สุ่มทีละส่วน):
//   NVARS -> V0 -> V1 -> V2 -> OP1 -> OP2 -> TARGET -> PUBLISH
//   - แต่ละขั้นหยิบบิตจาก LFSR 1 ครั้ง ถ้าค่าใช้ไม่ได้ (nvars=0, ตัวแปรซ้ำ, op=3)
//     ให้ "สุ่มใหม่" ในรอบหยิบถัดไป (อยู่ขั้นเดิม)  [op ไม่มีกรณีนี้แล้ว]
//   - op สุ่มจากบิตเดียว: 0 = AND, 1 = OR -> ไม่มี XOR และไม่มีทางได้ 3 จึงไม่ต้องสุ่มใหม่
//   - หยิบทุกๆ DRAW_GAP cycle เพราะ Galois LFSR เลื่อนทีละ 1 บิต/cycle
//     ถ้าหยิบติดกันทุก cycle ค่าที่ได้จะคล้ายกันมาก (แค่เลื่อนบิต) -> เว้นระยะให้บิตเปลี่ยนเยอะก่อน
//   - เก็บผลไว้ในตัวแปรพัก (n_*) แล้วค่อยคัดลอกไป output พร้อมกันตอน PUBLISH
//     -> จอของ M2 จะไม่เห็นโจทย์ครึ่งๆ กลางๆ ระหว่างสุ่ม
//   - ถ้า gen_start มาซ้ำระหว่างกำลังสุ่ม จะไม่สนใจ (ใช้เวลาสุ่มแค่ไม่ถึง 1 µs)
//   - ทุกโจทย์ "แก้ได้เสมอ": ตัวแปรไม่ซ้ำกัน + AND/OR ทำให้ได้ทั้ง 0 และ 1 ได้เสมอ
//     (เปิดทุกสวิตช์ที่โจทย์ใช้ = 1 ; ปิดหมด = 0)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module icu_expr_gen (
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
    // ------------------------------------------------------------ LFSR
    wire [15:0] lfsr_q;
    lfsr16 #(.SEED(16'hACE1)) u_lfsr (.clk(clk), .rst(rst), .q(lfsr_q));
    assign rnd = lfsr_q;

    // ------------------------------------------------------------ FSM
    localparam [3:0] S_IDLE    = 4'd0,
                     S_NVARS   = 4'd1,
                     S_V0      = 4'd2,
                     S_V1      = 4'd3,
                     S_V2      = 4'd4,
                     S_OP1     = 4'd5,
                     S_OP2     = 4'd6,
                     S_TARGET  = 4'd7,
                     S_PUBLISH = 4'd8;

    localparam integer DRAW_GAP = 8;   // หยิบค่าใหม่ทุก 8 cycle

    reg [3:0] state;
    reg [2:0] gap_cnt;                  // นับ 0..7
    wire      draw = (gap_cnt == DRAW_GAP - 1);

    // ตัวแปรพัก (ยังไม่ออก output)
    reg [1:0]        n_nvars;
    reg [`VAR_W-1:0] n_v0, n_v1, n_v2;
    reg [`OP_W-1:0]  n_op1, n_op2;
    reg              n_target;

    // บิตที่หยิบจาก LFSR ในแต่ละขั้น (ใช้คนละช่วงบิตกัน)
    wire [1:0]        pick_nvars = lfsr_q[1:0];
    wire [`VAR_W-1:0] pick_var   = lfsr_q[7:4];
    wire [`OP_W-1:0]  pick_op    = lfsr_q[10] ? `OP_OR : `OP_AND;   // AND/OR เท่านั้น
    wire              pick_bit   = lfsr_q[15];

    always @(posedge clk) begin
        if (rst) begin
            state       <= S_IDLE;
            gap_cnt     <= 3'd0;
            n_nvars     <= 2'd1;
            n_v0        <= 4'd0;  n_v1 <= 4'd0;  n_v2 <= 4'd0;
            n_op1       <= `OP_AND;
            n_op2       <= `OP_AND;
            n_target    <= 1'b1;
            // output เริ่มต้น: โจทย์ง่ายสุด "SW0 = 1" (เหมือน stub)
            expr_ready  <= 1'b0;
            expr_nvars  <= 2'd1;
            expr_v0     <= 4'd0;  expr_v1 <= 4'd0;  expr_v2 <= 4'd0;
            expr_op1    <= `OP_AND;
            expr_op2    <= `OP_AND;
            expr_target <= 1'b1;
        end else begin
            expr_ready <= 1'b0;                     // ค่าปกติ: ไม่ ready (เป็น pulse)
            gap_cnt    <= (state == S_IDLE) ? 3'd0 : gap_cnt + 3'd1;

            case (state)
                S_IDLE: if (gen_start) state <= S_NVARS;

                S_NVARS: if (draw) begin
                    if (pick_nvars != 2'd0) begin   // ได้ 0 -> อยู่ขั้นเดิม สุ่มใหม่
                        n_nvars <= pick_nvars;
                        state   <= S_V0;
                    end
                end

                S_V0: if (draw) begin
                    n_v0  <= pick_var;
                    state <= S_V1;
                end

                S_V1: begin
                    if (n_nvars < 2'd2) begin       // ไม่ใช้ v1 -> ใส่ 0 แล้วข้าม
                        n_v1  <= 4'd0;
                        state <= S_V2;
                    end else if (draw && pick_var != n_v0) begin
                        n_v1  <= pick_var;
                        state <= S_V2;
                    end
                end

                S_V2: begin
                    if (n_nvars < 2'd3) begin
                        n_v2  <= 4'd0;
                        state <= S_OP1;
                    end else if (draw && pick_var != n_v0 && pick_var != n_v1) begin
                        n_v2  <= pick_var;
                        state <= S_OP1;
                    end
                end

                S_OP1: begin
                    if (n_nvars < 2'd2) begin
                        n_op1 <= `OP_AND;
                        state <= S_OP2;
                    end else if (draw && pick_op != 2'd3) begin
                        n_op1 <= pick_op;
                        state <= S_OP2;
                    end
                end

                S_OP2: begin
                    if (n_nvars < 2'd3) begin
                        n_op2 <= `OP_AND;
                        state <= S_TARGET;
                    end else if (draw && pick_op != 2'd3) begin
                        n_op2 <= pick_op;
                        state <= S_TARGET;
                    end
                end

                S_TARGET: if (draw) begin
                    n_target <= pick_bit;
                    state    <= S_PUBLISH;
                end

                S_PUBLISH: begin                    // ออก output พร้อมกันทุกตัว
                    expr_nvars  <= n_nvars;
                    expr_v0     <= n_v0;
                    expr_v1     <= n_v1;
                    expr_v2     <= n_v2;
                    expr_op1    <= n_op1;
                    expr_op2    <= n_op2;
                    expr_target <= n_target;
                    expr_ready  <= 1'b1;
                    state       <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
