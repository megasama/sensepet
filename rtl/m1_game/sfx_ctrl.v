// =============================================================================
// sfx_ctrl.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// รวมคำขอเสียงหลายแหล่งให้เป็น sfx_start (1 cycle) + sfx_id ชุดเดียว
//
// เหตุผล: pwm_audio ของ M3 "เสียงใหม่ตัดเสียงเก่าทันที" ถ้า Feed แล้วอารมณ์เปลี่ยนตามมาอีก
//   2 cycle เสียงกินจะถูกตัดทิ้ง ตัวนี้จึงแยกคำขอเป็น 2 ชั้น
//   hi_*  = เสียงที่ผู้เล่นสั่ง / ICU  -> เล่นทันที (ตัดเสียงเก่าได้)
//   lo_*  = เสียงรอง (อารมณ์เปลี่ยน, ร้องหิว, เสียง ICU ตัวที่ 2)
//           -> ถ้ายังอยู่ในช่วง lock (0.6 วินาทีหลังเสียงล่าสุด) จะรอในคิว 1 ช่อง
//              แล้วเล่นทีหลังเมื่อ lock หมด ; lo_prio สูงกว่าแทนที่ของที่รออยู่ได้
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module sfx_ctrl #(
    parameter [3:0] LOCK_TENTHS = 4'd6
) (
    input  wire              clk,
    input  wire              rst,
    input  wire              tick_10hz,
    input  wire              hi_valid,
    input  wire [`SFX_W-1:0] hi_id,
    input  wire              lo_valid,
    input  wire [`SFX_W-1:0] lo_id,
    input  wire              lo_prio,
    output reg               sfx_start,
    output reg  [`SFX_W-1:0] sfx_id
);
    reg [3:0]        lock;
    reg              pend_v, pend_prio;
    reg [`SFX_W-1:0] pend_id;

    // ผู้สมัครเล่นเสียงรอง: คำขอใหม่ (ถ้า prio >= ของที่รอ) หรือของที่รออยู่
    wire             take_lo  = lo_valid && (!pend_v || (lo_prio >= pend_prio));
    wire             cand_v   = lo_valid || pend_v;
    wire [`SFX_W-1:0] cand_id = take_lo ? lo_id   : pend_id;
    wire             cand_pr  = take_lo ? lo_prio : pend_prio;

    always @(posedge clk) begin
        if (rst) begin
            lock      <= 4'd0;
            pend_v    <= 1'b0;
            pend_prio <= 1'b0;
            pend_id   <= {`SFX_W{1'b0}};
            sfx_start <= 1'b0;
            sfx_id    <= `SFX_CLICK;
        end else begin
            sfx_start <= 1'b0;
            if (tick_10hz && lock != 4'd0) lock <= lock - 4'd1;

            if (hi_valid) begin
                sfx_start <= 1'b1;
                sfx_id    <= hi_id;
                lock      <= LOCK_TENTHS;
                if (lo_valid && take_lo) begin     // คำขอรองที่มาพร้อมกัน: เข้าคิวไว้เล่นทีหลัง
                    pend_v    <= 1'b1;
                    pend_id   <= lo_id;
                    pend_prio <= lo_prio;
                end
            end else if (cand_v) begin
                if (lock == 4'd0) begin
                    sfx_start <= 1'b1;
                    sfx_id    <= cand_id;
                    lock      <= LOCK_TENTHS;
                    pend_v    <= 1'b0;
                end else begin
                    pend_v    <= 1'b1;
                    pend_id   <= cand_id;
                    pend_prio <= cand_pr;
                end
            end
        end
    end
endmodule

`default_nettype wire
