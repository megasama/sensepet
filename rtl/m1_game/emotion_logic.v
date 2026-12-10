// =============================================================================
// emotion_logic.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// เลือก emotion เดียวจากหลายเงื่อนไข ตามลำดับความสำคัญใน Proposal:
//     Sick  >  Dizzy  >  Hungry  >  Sleepy  >  Happy
//   Sick   : Health < 50            (และ Hot ถ้า HOT_IS_SICK = 1 ตาม Interface Spec)
//   Dizzy  : dizzy_active (เขย่า Level 3 ในช่วง 3 วินาที)
//   Hungry : Hunger < 50
//   Sleepy : กำลังหลับ (state = SLEEP)
//   Happy  : ไม่เข้าเงื่อนไขอื่นเลย
// เป็น combinational ล้วน ไม่มี clock
//
// HOT_IS_SICK:
//   1 = ร้อน (Hot) นับเป็น Sick ด้วย  -> ตาม Interface Spec / คู่มือ M1 (ค่าเริ่มต้น)
//   0 = Sick เฉพาะ Health < 50        -> ตามตัวอักษรของ Proposal
//   (ทั้งสองเอกสารไม่ตรงกัน ดูหมายเหตุในรายงานสรุป)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module emotion_logic #(
    parameter HOT_IS_SICK = 1
) (
    input  wire [`STAT_W-1:0] hunger,
    input  wire [`STAT_W-1:0] health,
    input  wire               hot,           // temp_level == TEMP_HOT
    input  wire               dizzy_active,
    input  wire               sleeping,      // state == ST_SLEEP
    output reg  [`EMO_W-1:0]  emotion
);
    wire sick   = (health < `TH_NORMAL) || (HOT_IS_SICK != 0 && hot);
    wire hungry = (hunger < `TH_NORMAL);

    always @(*) begin
        if      (sick)         emotion = `EMO_SICK;
        else if (dizzy_active) emotion = `EMO_DIZZY;
        else if (hungry)       emotion = `EMO_HUNGRY;
        else if (sleeping)     emotion = `EMO_SLEEPY;
        else                   emotion = `EMO_HAPPY;
    end
endmodule

`default_nettype wire
