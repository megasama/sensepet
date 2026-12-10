// =============================================================================
// game_fsm.v  —  เจ้าของ: Karnsinee (M1)
// -----------------------------------------------------------------------------
// state หลักของเกม + เมนู + ตั้งชื่อ/สี + sleep + animation + คำสั่งไป stat_engine + เสียง
//
//   TITLE --BTNC--> SETUP(ชื่อ) --BTNC--> SETUP(สี) --BTNC--> AWAKE
//   AWAKE --Lights Off หรือ Happiness <= 25--> SLEEP   (จำเหตุผลไว้ 1 บิต sleep_lights)
//   SLEEP --(ง่วง) Happiness >= 80  หรือ  (ปิดไฟ) เขย่า Level >= 2--> AWAKE
//   AWAKE/SLEEP --นับถอยหลังถึง 0 หรือ stat ใด = 0--> ICU   (ไม่ต้องตื่นก่อน)
//   ICU --ถูกครบ 3 ข้อ--> AWAKE ; ICU --ผิด 1 ข้อ--> DEAD ; DEAD --BTNC--> TITLE (+Game Reset)
//
// Game Reset = game_rst (combinational ภายใน game_core เท่านั้น ไม่ออกนอกโมดูล)
//   รีเซ็ตเฉพาะ stat/age/ICU + ค่าต่างๆ ในไฟล์นี้ ไม่แตะ sensor / VGA
//
// กฎที่ตัดสินใจเพิ่ม (Proposal/Interface Spec ไม่ได้ระบุ — ดูรายงานสรุป):
//   * ระหว่าง animation ของ action (Feed/Play/Medicine) 2 วินาที ไม่รับ BTNL/BTNR/BTNC
//     animation จากการเขย่า (NOTICE/JUMP) ไม่ล็อกเมนู
//   * ตอนหลับ: Feed/Play กดแล้วเงียบ ไม่ทำอะไร ; Medicine และเปลี่ยนสีทำได้ ; Lights Off ไม่ทำอะไร
//   * ตอนหลับ เขย่า Level 3 นับเป็น Level 2 (ไม่มึน) ตาม Interface Spec
//   * หลับด้วย Lights Off แล้วเขย่า L2 จน Happiness ยัง <= 25 -> ไม่ตื่น (กลายเป็นหลับแบบง่วง)
//     กันตื่นแล้วหลับซ้ำทันที
//   * ชื่อเริ่มต้น "MOCHI" (แก้ได้ที่ DEFAULT_NAME) ; ถ้าชื่อว่างทั้งหมดจะไม่ยอมไปหน้าเลือกสี
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module game_fsm #(
    // M=13 O=15 C=3 H=8 I=9 ว่าง=0   (ตัวที่ 0 อยู่บิตล่างสุด)
    parameter [`NAME_W-1:0] DEFAULT_NAME = {5'd0, 5'd9, 5'd8, 5'd3, 5'd15, 5'd13},
    parameter [5:0]         SHAKE_ANIM_TENTHS = 6'd15      // animation เขย่า 1.5 วินาที
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 tick_10hz,
    input  wire                 tick_1hz,
    // ผู้เล่น
    input  wire [4:0]           btn_pulse,
    input  wire [4:0]           btn_level,
    // sensor
    input  wire                 shake_event,
    input  wire [`SHAKE_W-1:0]  shake_level,
    input  wire [6:0]           shake_amt,         // clamp แล้ว
    // ค่า stat / อารมณ์ / ICU
    input  wire [`STAT_W-1:0]   hunger,
    input  wire [`STAT_W-1:0]   happiness,
    input  wire [`EMO_W-1:0]    emotion,
    input  wire                 icu_trigger,
    input  wire                 ev_correct,
    input  wire                 ev_survive,
    input  wire                 ev_wrong,
    // ออก
    output wire                 game_rst,
    output wire                 fast_mode,
    output reg  [`ST_W-1:0]     state,
    output reg                  setup_phase,
    output reg  [`MENU_W-1:0]   menu_sel,
    output reg  [`COLOR_W-1:0]  pet_color,
    output reg  [`NAME_W-1:0]   name_chars,
    output reg  [2:0]           name_cursor,
    output wire [`ANIM_W-1:0]   anim_id,
    output wire                 dizzy_active,
    // คำสั่งไป stat_engine (pulse)
    output reg                  cmd_feed,
    output reg                  cmd_play,
    output reg                  cmd_med,
    output reg                  cmd_shake2,
    output reg                  cmd_shake3,
    // คำขอเสียง
    output reg                  hi_valid,
    output reg  [`SFX_W-1:0]    hi_id,
    output reg                  lo_valid,
    output reg  [`SFX_W-1:0]    lo_id,
    output reg                  lo_prio
);
    // ---------------------------------------------------------------- สัญญาณช่วย
    wire in_play  = (state == `ST_AWAKE) || (state == `ST_SLEEP);
    wire sleeping = (state == `ST_SLEEP);

    reg        sleep_lights;          // 1 = หลับเพราะ Lights Off ; 0 = หลับเพราะง่วง
    reg [5:0]  anim_cnt;              // นับถอยหลัง หน่วย 100 ms
    reg [`ANIM_W-1:0] anim_r;
    reg        anim_lock;             // 1 = animation ของ action (ล็อกเมนู)
    reg [5:0]  dizzy_cnt;             // หน่วย 100 ms
    reg [`EMO_W-1:0] emo_prev;
    reg [3:0]  hb_cnt;                // นับวินาทีสำหรับเสียงร้องหิว

    wire act_lock = anim_lock && (anim_cnt != 6'd0);
    wire cmd_busy = cmd_feed | cmd_play | cmd_med | cmd_shake2 | cmd_shake3;

    assign game_rst     = (state == `ST_DEAD) && btn_pulse[`BTN_C];
    assign fast_mode    = btn_level[`BTN_U] && in_play;
    assign anim_id      = (anim_cnt != 6'd0) ? anim_r : `ANIM_IDLE;
    assign dizzy_active = (dizzy_cnt != 6'd0) && (state == `ST_AWAKE);

    // happiness หลังบวก shake_amt (กว้าง 8 บิต กันล้น)
    wire [7:0] hp_after = {1'b0, happiness} + {1'b0, shake_amt};

    // ตัวแปรชั่วคราว (blocking) ภายใน always
    reg [`ST_W-1:0] ns;
    reg [4:0]       ch;

    always @(posedge clk) begin
        // ---- ค่าเริ่มต้นของ pulse ทุก cycle
        cmd_feed   <= 1'b0;
        cmd_play   <= 1'b0;
        cmd_med    <= 1'b0;
        cmd_shake2 <= 1'b0;
        cmd_shake3 <= 1'b0;
        hi_valid   <= 1'b0;
        lo_valid   <= 1'b0;
        lo_prio    <= 1'b0;

        if (rst) begin
            state        <= `ST_TITLE;
            setup_phase  <= `SETUP_NAME;
            menu_sel     <= `MENU_FEED;
            pet_color    <= `COLOR_PINK;
            name_chars   <= DEFAULT_NAME;
            name_cursor  <= 3'd0;
            sleep_lights <= 1'b0;
            anim_cnt     <= 6'd0;
            anim_r       <= `ANIM_IDLE;
            anim_lock    <= 1'b0;
            dizzy_cnt    <= 6'd0;
            emo_prev     <= `EMO_HAPPY;
            hb_cnt       <= 4'd0;
            hi_id        <= `SFX_CLICK;
            lo_id        <= `SFX_CLICK;
        end else begin
            ns       = state;
            emo_prev <= emotion;

            // ---- ตัวจับเวลา (หน่วย 100 ms)
            if (tick_10hz) begin
                if (anim_cnt  != 6'd0) anim_cnt  <= anim_cnt  - 6'd1;
                if (dizzy_cnt != 6'd0) dizzy_cnt <= dizzy_cnt - 6'd1;
            end

            case (state)
            // ============================================================ TITLE
            `ST_TITLE: begin
                if (btn_pulse[`BTN_C]) begin
                    ns          = `ST_SETUP;
                    setup_phase <= `SETUP_NAME;
                    name_cursor <= 3'd0;
                    hi_valid    <= 1'b1;  hi_id <= `SFX_CLICK;
                end
            end

            // ============================================================ SETUP
            `ST_SETUP: begin
                if (setup_phase == `SETUP_NAME) begin
                    // L/R = เลื่อน cursor ; U/D = เปลี่ยนตัวอักษร (วน 0..26) ; C = ไปเลือกสี
                    if (btn_pulse[`BTN_L]) begin
                        if (name_cursor != 3'd0) name_cursor <= name_cursor - 3'd1;
                        hi_valid <= 1'b1;  hi_id <= `SFX_CLICK;
                    end
                    if (btn_pulse[`BTN_R]) begin
                        if (name_cursor != `NAME_LEN - 1) name_cursor <= name_cursor + 3'd1;
                        hi_valid <= 1'b1;  hi_id <= `SFX_CLICK;
                    end
                    if (btn_pulse[`BTN_U] || btn_pulse[`BTN_D]) begin
                        ch = name_chars[name_cursor*`CHAR_W +: `CHAR_W];
                        if (btn_pulse[`BTN_U])
                            ch = (ch == `CH_Z) ? `CH_SPACE : ch + 5'd1;
                        else
                            ch = (ch == `CH_SPACE) ? `CH_Z : ch - 5'd1;
                        name_chars[name_cursor*`CHAR_W +: `CHAR_W] <= ch;
                        hi_valid <= 1'b1;  hi_id <= `SFX_CLICK;
                    end
                    if (btn_pulse[`BTN_C] && (name_chars != {`NAME_W{1'b0}})) begin
                        setup_phase <= `SETUP_COLOR;
                        hi_valid    <= 1'b1;  hi_id <= `SFX_CLICK;
                    end
                end else begin
                    // L/R = เปลี่ยนสี ; C = เริ่มเกม
                    if (btn_pulse[`BTN_L]) begin
                        pet_color <= pet_color - 2'd1;
                        hi_valid  <= 1'b1;  hi_id <= `SFX_CLICK;
                    end
                    if (btn_pulse[`BTN_R]) begin
                        pet_color <= pet_color + 2'd1;
                        hi_valid  <= 1'b1;  hi_id <= `SFX_CLICK;
                    end
                    if (btn_pulse[`BTN_C]) begin
                        ns           = `ST_AWAKE;
                        menu_sel     <= `MENU_FEED;
                        sleep_lights <= 1'b0;
                        hi_valid     <= 1'b1;  hi_id <= `SFX_HAPPY;
                    end
                end
            end

            // ============================================================ AWAKE / SLEEP
            `ST_AWAKE, `ST_SLEEP: begin
                if (icu_trigger) begin
                    // ICU สำคัญสุด: เข้าตรงๆ จาก AWAKE หรือ SLEEP
                    ns        = `ST_ICU;
                    anim_cnt  <= 6'd0;
                    dizzy_cnt <= 6'd0;
                end else begin
                    // ---------------- เขย่า (shake_event = pulse ; level/amt ค้างค่า)
                    if (shake_event) begin
                        case (shake_level)
                        `SHAKE_L1: if (!sleeping) begin          // เขย่าเบา: pet สังเกตเห็น
                            if (!act_lock) begin
                                anim_r    <= `ANIM_NOTICE;
                                anim_cnt  <= SHAKE_ANIM_TENTHS;
                                anim_lock <= 1'b0;
                            end
                            hi_valid <= 1'b1;  hi_id <= `SFX_CLICK;
                        end
                        `SHAKE_L2, `SHAKE_L3: begin
                            if (sleeping || shake_level == `SHAKE_L2) begin
                                // เขย่ากลาง (หรือแรงตอนหลับ): Happiness += shake_amt
                                cmd_shake2 <= 1'b1;
                                hi_valid   <= 1'b1;
                                if (sleeping) begin
                                    hi_id <= `SFX_CLICK;
                                    if (sleep_lights) begin       // ตื่นด้วยการเขย่า (L2 ขึ้นไป)
                                        if (hp_after > {1'b0, `SLEEPY_TH}) ns = `ST_AWAKE;
                                        else sleep_lights <= 1'b0; // ยังง่วงอยู่ -> ต้องรอ >= 80
                                    end
                                end else begin
                                    hi_id <= `SFX_PLAY;
                                    if (!act_lock) begin
                                        anim_r    <= `ANIM_JUMP;
                                        anim_cnt  <= SHAKE_ANIM_TENTHS;
                                        anim_lock <= 1'b0;
                                    end
                                end
                            end else begin
                                // เขย่าแรง (ตื่นอยู่): มึน + Happiness -10 + Health -5
                                cmd_shake3 <= 1'b1;
                                dizzy_cnt  <= `DIZZY_TENTHS;
                                hi_valid   <= 1'b1;  hi_id <= `SFX_DIZZY;
                            end
                        end
                        default: ;
                        endcase
                    end

                    // ---------------- เมนู (ไม่รับคำสั่งระหว่าง animation ของ action)
                    if (!act_lock) begin
                        if (btn_pulse[`BTN_L]) begin
                            menu_sel <= (menu_sel == `MENU_FEED) ? (`MENU_COUNT - 1) : (menu_sel - 3'd1);
                            hi_valid <= 1'b1;  hi_id <= `SFX_CLICK;
                        end else if (btn_pulse[`BTN_R]) begin
                            menu_sel <= (menu_sel == `MENU_COUNT - 1) ? `MENU_FEED : (menu_sel + 3'd1);
                            hi_valid <= 1'b1;  hi_id <= `SFX_CLICK;
                        end

                        if (btn_pulse[`BTN_C]) begin
                            case (menu_sel)
                            `MENU_FEED: if (!sleeping) begin
                                cmd_feed  <= 1'b1;
                                anim_r    <= `ANIM_EAT;  anim_cnt <= `ANIM_TENTHS;  anim_lock <= 1'b1;
                                hi_valid  <= 1'b1;  hi_id <= `SFX_EAT;
                            end
                            `MENU_PLAY: if (!sleeping) begin
                                cmd_play  <= 1'b1;
                                anim_r    <= `ANIM_PLAY; anim_cnt <= `ANIM_TENTHS;  anim_lock <= 1'b1;
                                hi_valid  <= 1'b1;  hi_id <= `SFX_PLAY;
                            end
                            `MENU_MED: begin                    // ตอนหลับก็ใช้ยาได้
                                cmd_med   <= 1'b1;
                                hi_valid  <= 1'b1;  hi_id <= `SFX_MED;
                                if (!sleeping) begin
                                    anim_r <= `ANIM_MED; anim_cnt <= `ANIM_TENTHS;  anim_lock <= 1'b1;
                                end
                            end
                            `MENU_LIGHT: if (!sleeping) begin
                                ns           = `ST_SLEEP;
                                sleep_lights <= 1'b1;
                                anim_cnt     <= 6'd0;
                                dizzy_cnt    <= 6'd0;
                                hi_valid     <= 1'b1;  hi_id <= `SFX_SLEEP;
                            end
                            `MENU_COLOR: begin
                                pet_color <= pet_color + 2'd1;
                                hi_valid  <= 1'b1;  hi_id <= `SFX_CLICK;
                            end
                            default: ;
                            endcase
                        end
                    end

                    // ---------------- หลับ/ตื่นอัตโนมัติ (เมื่อยังไม่มีการเปลี่ยน state ข้างบน)
                    if (ns == state) begin
                        if (!sleeping) begin
                            // รอ stat_engine อัปเดตก่อน (cmd_busy) กันหลับซ้ำตอนเพิ่งตื่น
                            if (happiness <= `SLEEPY_TH && !cmd_busy) begin
                                ns           = `ST_SLEEP;
                                sleep_lights <= 1'b0;
                                anim_cnt     <= 6'd0;
                                dizzy_cnt    <= 6'd0;
                                hi_valid     <= 1'b1;  hi_id <= `SFX_SLEEP;
                            end
                        end else begin
                            if (!sleep_lights && happiness >= `WAKE_TH) ns = `ST_AWAKE;
                        end
                    end

                    // ---------------- เสียงรอง: อารมณ์เปลี่ยน
                    if (emotion != emo_prev) begin
                        case (emotion)
                            `EMO_HAPPY:  begin lo_valid <= 1'b1; lo_id <= `SFX_HAPPY;  end
                            `EMO_HUNGRY: begin lo_valid <= 1'b1; lo_id <= `SFX_HUNGRY; end
                            `EMO_SICK:   begin lo_valid <= 1'b1; lo_id <= `SFX_SICK;   end
                            default: ;     // Dizzy / Sleepy มีเสียงของตัวเองตอนเกิดเหตุแล้ว
                        endcase
                    end
                end

                // ---------------- ร้องหิวซ้ำทุก HUNGRY_BEEP_SEC วินาที (ตอนตื่น และ Hunger < 50)
                if (state != `ST_AWAKE || hunger >= `TH_NORMAL ||
                    (emotion == `EMO_HUNGRY && emo_prev != `EMO_HUNGRY)) begin
                    hb_cnt <= 4'd0;
                end else if (tick_1hz) begin
                    if (hb_cnt >= `HUNGRY_BEEP_SEC - 1) begin
                        hb_cnt   <= 4'd0;
                        lo_valid <= 1'b1;  lo_id <= `SFX_HUNGRY;
                    end else begin
                        hb_cnt <= hb_cnt + 4'd1;
                    end
                end
            end

            // ============================================================ ICU
            `ST_ICU: begin
                if (ev_correct) begin
                    hi_valid <= 1'b1;  hi_id <= `SFX_CORRECT;
                end
                if (ev_survive) begin
                    ns       = `ST_AWAKE;             // stat ถูก revive พร้อมกันใน stat_engine
                    lo_valid <= 1'b1;  lo_id <= `SFX_SURVIVE;  lo_prio <= 1'b1;
                end else if (ev_wrong) begin
                    ns       = `ST_DEAD;
                    hi_valid <= 1'b1;  hi_id <= `SFX_WRONG;
                    lo_valid <= 1'b1;  lo_id <= `SFX_DIE;      lo_prio <= 1'b1;
                end
            end

            // ============================================================ DEAD
            `ST_DEAD: begin
                if (btn_pulse[`BTN_C]) begin
                    // Game Reset: เกมเริ่มใหม่ (stat/age/ICU รีเซ็ตผ่าน game_rst)
                    ns           = `ST_TITLE;
                    setup_phase  <= `SETUP_NAME;
                    menu_sel     <= `MENU_FEED;
                    pet_color    <= `COLOR_PINK;
                    name_chars   <= DEFAULT_NAME;
                    name_cursor  <= 3'd0;
                    sleep_lights <= 1'b0;
                    anim_cnt     <= 6'd0;
                    dizzy_cnt    <= 6'd0;
                    hb_cnt       <= 4'd0;
                    hi_valid     <= 1'b1;  hi_id <= `SFX_CLICK;
                end
            end

            default: ns = `ST_TITLE;
            endcase

            state <= ns;
        end
    end
endmodule

`default_nettype wire
