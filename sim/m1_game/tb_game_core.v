// =============================================================================
// tb_game_core: เล่นทั้งเกมกับ game_core จริง (ต่อกับ clock_tick_gen + icu_expr_gen_stub ของทีม)
//   TITLE -> ตั้งชื่อ/สี -> Feed/Play/Medicine/สี -> shake L1/L2/L3 -> ร้อน
//   -> Lights Off แล้วเขย่าตื่น -> หลับเอง(Happiness<=25) แล้วเขย่าจน 80 ตื่น
//   -> นับถอยหลัง เริ่ม/หยุด -> ICU 3 ข้อรอด -> หลับอยู่แล้วเข้า ICU ตรง -> ตอบผิดตาย -> New Game
// เวลาใน sim: CLK_HZ = 10_000  =>  1 วินาทีจริง = 10_000 cycle
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module tb_game_core;
    localparam integer SEC = 10000;               // cycle ต่อ 1 วินาที (CLK_HZ ใน sim)
    reg clk = 0; always #5 clk = ~clk;
    reg rst = 1;

    // ---------------- ตัวสร้าง tick จริงของทีม (ลด CLK_HZ ให้ sim เร็ว)
    wire pix_ce, tick_1khz, tick_10hz, tick_1hz, game_tick, blink, fast_mode;
    clock_tick_gen #(.CLK_HZ(10_000), .FAST_MULT(`FAST_MULT)) u_ticks (
        .clk(clk), .rst(rst), .fast_mode(fast_mode),
        .pix_ce(pix_ce), .tick_1khz(tick_1khz), .tick_10hz(tick_10hz),
        .tick_1hz(tick_1hz), .game_tick(game_tick), .blink(blink));

    // ---------------- stimulus
    reg [4:0]  btn_pulse = 0, btn_level = 0;
    reg [15:0] sw = 0;
    reg [1:0]  temp_level = 0;
    reg        shake_event = 0; reg [1:0] shake_level = 0; reg [6:0] shake_amt = 7'd10;

    // ---------------- icu_expr_gen_stub (ผู้ส่งโจทย์จำลองของ M5)
    wire expr_gen_start, expr_ready, expr_target; wire [1:0] expr_nvars;
    wire [3:0] expr_v0, expr_v1, expr_v2; wire [1:0] expr_op1, expr_op2; wire [15:0] rnd;
    icu_expr_gen_stub u_expr (.clk(clk), .rst(rst), .gen_start(expr_gen_start),
        .expr_ready(expr_ready), .expr_nvars(expr_nvars), .expr_v0(expr_v0), .expr_v1(expr_v1),
        .expr_v2(expr_v2), .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target), .rnd(rnd));

    // ---------------- DUT
    wire [2:0] game_state; wire setup_phase;
    wire [6:0] hunger, happiness, health;
    wire [2:0] emotion, menu_sel; wire [1:0] pet_color; wire [29:0] name_chars; wire [2:0] name_cursor;
    wire [2:0] anim_id; wire dizzy_active, critical_active; wire [5:0] countdown_sec; wire [13:0] age_days;
    wire [1:0] icu_round; wire sfx_start; wire [3:0] sfx_id; wire heartbeat_en, warn_en;

    game_core dut (
        .clk(clk), .rst(rst), .game_tick(game_tick), .tick_10hz(tick_10hz), .tick_1hz(tick_1hz),
        .btn_pulse(btn_pulse), .btn_level(btn_level), .sw(sw),
        .temp_level(temp_level), .shake_event(shake_event), .shake_level(shake_level), .shake_amt(shake_amt),
        .expr_ready(expr_ready), .expr_nvars(expr_nvars), .expr_v0(expr_v0), .expr_v1(expr_v1), .expr_v2(expr_v2),
        .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target), .expr_gen_start(expr_gen_start),
        .fast_mode(fast_mode), .game_state(game_state), .setup_phase(setup_phase),
        .hunger(hunger), .happiness(happiness), .health(health), .emotion(emotion),
        .menu_sel(menu_sel), .pet_color(pet_color), .name_chars(name_chars), .name_cursor(name_cursor),
        .anim_id(anim_id), .dizzy_active(dizzy_active), .critical_active(critical_active),
        .countdown_sec(countdown_sec), .age_days(age_days), .icu_round(icu_round),
        .sfx_start(sfx_start), .sfx_id(sfx_id), .heartbeat_en(heartbeat_en), .warn_en(warn_en));

    // ---------------- ตัวช่วย
    integer errors = 0;
    integer sfx_cnt [0:15];
    integer ii;
    initial for (ii = 0; ii < 16; ii = ii + 1) sfx_cnt[ii] = 0;
    always @(posedge clk) if (sfx_start) sfx_cnt[sfx_id] <= sfx_cnt[sfx_id] + 1;
    task clr_sfx; integer j; begin for (j = 0; j < 16; j = j + 1) sfx_cnt[j] = 0; end endtask

    // จับ SLEEP -> AWAKE โดยตรง และ AWAKE -> SLEEP ทุกครั้ง (กัน flicker หลับ-ตื่น)
    reg [2:0] st_prev = 0;
    integer wake_events = 0, sleep_events = 0, sleep_to_icu = 0, sleep_to_awake_before_icu = 0;
    always @(posedge clk) begin
        st_prev <= game_state;
        if (st_prev == `ST_SLEEP && game_state == `ST_AWAKE) wake_events  <= wake_events + 1;
        if (st_prev == `ST_AWAKE && game_state == `ST_SLEEP) sleep_events <= sleep_events + 1;
        if (st_prev == `ST_SLEEP && game_state == `ST_ICU)   sleep_to_icu <= sleep_to_icu + 1;
    end

    task chk; input [255:0] name; input integer got; input integer exp;
        begin if (got !== exp) begin errors = errors + 1; $display("FAIL [t=%0t] %0s: got %0d expected %0d", $time, name, got, exp); end end
    endtask
    task chk_range; input [255:0] name; input integer got; input integer lo; input integer hi;
        begin if (got < lo || got > hi) begin errors = errors + 1; $display("FAIL [t=%0t] %0s: got %0d expected %0d..%0d", $time, name, got, lo, hi); end end
    endtask
    task wait_cycles; input integer k; begin repeat (k) @(posedge clk); #1; end endtask
    task wait_sec; input integer s; begin repeat (s * SEC) @(posedge clk); #1; end endtask
    task press; input integer b;
        begin @(posedge clk); btn_pulse <= (5'd1 << b); @(posedge clk); btn_pulse <= 0; wait_cycles(8); end
    endtask
    task shake; input [1:0] lvl; input [6:0] amt;
        begin @(posedge clk); shake_level <= lvl; shake_amt <= amt; shake_event <= 1;
              @(posedge clk); shake_event <= 0; wait_cycles(8); end
    endtask
    task go_menu; input integer target;     // เลื่อนเมนูด้วย BTNR จนถึงรายการที่ต้องการ
        integer guard; begin guard = 0;
            while (menu_sel !== target && guard < 8) begin press(`BTN_R); guard = guard + 1; end
        end
    endtask
    task reset_system; begin
        @(posedge clk); rst <= 1; btn_level <= 0; sw <= 0; temp_level <= 0;
        wait_cycles(5); rst <= 0; wait_cycles(5); end
    endtask
    // เริ่มเกมใหม่ไปถึง AWAKE (ชื่อ/สีเริ่มต้น)
    task start_game; begin
        press(`BTN_C); press(`BTN_C); press(`BTN_C); wait_cycles(5); end
    endtask

    // หา sw ที่ทำให้โจทย์ปัจจุบัน "ถูก" (want=1) หรือ "ผิด" (want=0)
    reg [15:0] cand; reg pa, pb, pc, pr1, pr2, pval; reg [3:0] combo; reg found;
    task solve_sw; input want;
    begin
        found = 0; cand = 16'h0000;
        for (combo = 0; combo < 8; combo = combo + 1) begin
            pa = combo[0]; pb = combo[1]; pc = combo[2];
            pr1 = (expr_op1 == `OP_AND) ? (pa & pb) : (expr_op1 == `OP_OR) ? (pa | pb) : (pa ^ pb);
            pr2 = (expr_op2 == `OP_AND) ? (pr1 & pc) : (expr_op2 == `OP_OR) ? (pr1 | pc) : (pr1 ^ pc);
            pval = (expr_nvars == 2) ? pr1 : (expr_nvars == 3) ? pr2 : pa;
            if (!found && ((pval == expr_target) == want)) begin
                found = 1; cand = 16'h0000;
                cand[expr_v0] = pa;
                if (expr_nvars >= 2) cand[expr_v1] = pb;
                if (expr_nvars >= 3) cand[expr_v2] = pc;
            end
        end
        if (!found) begin errors = errors + 1; $display("FAIL: no satisfying switch assignment for the expression"); end
        sw = cand;
    end
    endtask

    task wait_state; input [2:0] st; input integer max_cycles; integer w;
    begin
        w = 0; while (game_state !== st && w < max_cycles) begin @(posedge clk); w = w + 1; end
        if (game_state !== st) begin errors = errors + 1; $display("FAIL [t=%0t] timeout waiting for state %0d (now %0d)", $time, st, game_state); end
    end
    endtask

    // ---------------- watchdog
    initial begin #4_000_000_000; $display("FAIL: tb_game_core watchdog timeout"); $finish; end

    integer i, hungry_before, k;
    reg [2:0] phase_dummy;

    initial begin
        wait_cycles(5); rst <= 0; wait_cycles(5);

        // ================================================= 1) TITLE -> SETUP -> AWAKE
        chk("reset: state TITLE", game_state, `ST_TITLE);
        chk("reset: hunger", hunger, 80); chk("reset: happiness", happiness, 80); chk("reset: health", health, 80);
        chk("reset: not critical", critical_active, 0);
        chk("TITLE: fast_mode off even with BTNU", fast_mode, 0);
        btn_level[`BTN_U] = 1; wait_cycles(5); chk("TITLE: BTNU does not speed time", fast_mode, 0); btn_level[`BTN_U] = 0;

        press(`BTN_C);
        chk("TITLE -> SETUP", game_state, `ST_SETUP); chk("SETUP starts at NAME", setup_phase, `SETUP_NAME);
        chk("cursor starts 0", name_cursor, 0);
        // แก้ชื่อ: ตัวที่ 0 จาก M(13) -> P(16)
        press(`BTN_U); press(`BTN_U); press(`BTN_U);
        chk("char0 = P", name_chars[4:0], 16);
        press(`BTN_D); chk("char0 D -> O", name_chars[4:0], 15); press(`BTN_U);
        // เลื่อน cursor ทับขอบ (clamp)
        for (i = 0; i < 8; i = i + 1) press(`BTN_R);
        chk("cursor clamps at 5", name_cursor, 5);
        // ตัวที่ 5 เป็นช่องว่าง(0): D -> Z (วน) ; U -> ช่องว่าง (วน)
        chk("char5 starts blank", name_chars[29:25], 0);
        press(`BTN_D); chk("blank D wraps to Z", name_chars[29:25], 26);
        press(`BTN_U); chk("Z U wraps to blank", name_chars[29:25], 0);
        for (i = 0; i < 8; i = i + 1) press(`BTN_L);
        chk("cursor clamps at 0", name_cursor, 0);
        // ชื่อว่างทั้งหมดต้องไม่ผ่านไปหน้าสี
        @(negedge clk); dut.u_fsm.name_chars = 30'd0; press(`BTN_C);
        chk("blank name rejected", setup_phase, `SETUP_NAME); chk("still in SETUP", game_state, `ST_SETUP);
        @(negedge clk); dut.u_fsm.name_chars = {5'd0, 5'd9, 5'd8, 5'd3, 5'd15, 5'd16};   // "PCHOI"
        press(`BTN_C);
        chk("NAME -> COLOR", setup_phase, `SETUP_COLOR);
        press(`BTN_L); chk("color L wraps pink->butter", pet_color, `COLOR_BUTTER);
        press(`BTN_R); chk("color R -> pink", pet_color, `COLOR_PINK);
        press(`BTN_R); chk("color R -> mint", pet_color, `COLOR_MINT);
        press(`BTN_C);
        chk("SETUP -> AWAKE", game_state, `ST_AWAKE); chk("menu starts at FEED", menu_sel, `MENU_FEED);
        chk("name kept", name_chars[4:0], 16); chk("color kept", pet_color, `COLOR_MINT);
        chk("AWAKE emotion Happy", emotion, `EMO_HAPPY); chk("anim idle", anim_id, `ANIM_IDLE);
        chk("age 0 at start", age_days, 0);

        // ================================================= 2) Feed / Play / Medicine / Color
        @(negedge clk); dut.u_stat.hunger = 7'd60; dut.u_stat.happiness = 7'd60; dut.u_stat.health = 7'd60; wait_cycles(3);
        clr_sfx; press(`BTN_C);                     // menu = FEED
        chk("feed anim EAT", anim_id, `ANIM_EAT);
        chk_range("feed +20", hunger, 79, 80);
        wait_cycles(20); chk("feed sfx EAT", sfx_cnt[`SFX_EAT], 1);
        // ระหว่าง animation ไม่รับคำสั่ง
        press(`BTN_R); chk("menu locked during action anim", menu_sel, `MENU_FEED);
        go_menu(`MENU_PLAY); press(`BTN_C);
        chk_range("play ignored during anim", happiness, 59, 60); chk("no PLAY sfx during anim", sfx_cnt[`SFX_PLAY], 0);
        wait_sec(2); wait_cycles(2000);
        chk("anim returns idle after 2 s", anim_id, `ANIM_IDLE);
        go_menu(`MENU_PLAY); press(`BTN_C);
        chk("play anim", anim_id, `ANIM_PLAY); chk_range("play +15", happiness, 74, 75);
        wait_sec(3);
        go_menu(`MENU_MED); clr_sfx; press(`BTN_C);
        chk("med anim", anim_id, `ANIM_MED); chk_range("med +25", health, 84, 85);
        wait_cycles(20); chk("med sfx", sfx_cnt[`SFX_MED], 1);
        wait_sec(3);
        // เมนู wrap: FEED -L-> COLOR ; COLOR -R-> FEED
        go_menu(`MENU_FEED); press(`BTN_L); chk("menu L wraps FEED -> COLOR", menu_sel, `MENU_COLOR);
        press(`BTN_C); chk("color change via menu", pet_color, `COLOR_LAVENDER);
        chk("color change has no anim lock", anim_id, `ANIM_IDLE);
        press(`BTN_R); chk("menu R wraps COLOR -> FEED", menu_sel, `MENU_FEED);

        // ================================================= 3) shake 3 ระดับ
        @(negedge clk); dut.u_stat.happiness = 7'd50; dut.u_stat.health = 7'd80; dut.u_stat.hunger = 7'd80; wait_cycles(3);
        shake(`SHAKE_L1, 7'd10);
        chk("L1: anim NOTICE", anim_id, `ANIM_NOTICE); chk_range("L1: happiness unchanged", happiness, 49, 50);
        wait_sec(2);
        shake(`SHAKE_L2, 7'd12);
        chk("L2: anim JUMP", anim_id, `ANIM_JUMP); chk_range("L2: happiness +12", happiness, 61, 62);
        chk("L2 does not lock menu: still can move", menu_sel, `MENU_FEED); press(`BTN_R); chk("menu moves during JUMP", menu_sel, `MENU_PLAY);
        wait_sec(2);
        @(negedge clk); dut.u_stat.happiness = 7'd60; wait_cycles(3);
        clr_sfx; shake(`SHAKE_L3, 7'd10);
        chk("L3: dizzy_active", dizzy_active, 1); chk("L3: emotion DIZZY", emotion, `EMO_DIZZY);
        chk_range("L3: happiness -10", happiness, 49, 50); chk_range("L3: health -5", health, 74, 75);
        chk("L3 dizzy sfx", sfx_cnt[`SFX_DIZZY], 1);
        wait_sec(2); chk("still dizzy at 2 s", dizzy_active, 1);
        wait_sec(2); chk("dizzy over after ~3 s", dizzy_active, 0); chk("emotion back to HAPPY", emotion, `EMO_HAPPY);
        // shake_amt ผิดปกติ (0) ต้องถูก clamp เป็นขั้นต่ำ 5
        @(negedge clk); dut.u_stat.happiness = 7'd50; wait_cycles(3); shake(`SHAKE_L2, 7'd0);
        chk_range("L2 with amt=0 clamps to min 5", happiness, 54, 55);
        wait_sec(2);

        // ================================================= 4) อุณหภูมิ
        temp_level = `TEMP_WARM; wait_cycles(10); chk("Warm: emotion unchanged", emotion, `EMO_HAPPY);
        temp_level = `TEMP_HOT;  wait_cycles(10); chk("Hot: emotion SICK", emotion, `EMO_SICK);
        temp_level = `TEMP_NORMAL; wait_cycles(10); chk("cooled: emotion HAPPY", emotion, `EMO_HAPPY);

        // ================================================= 5) Lights Off แล้วเขย่าตื่น
        @(negedge clk); dut.u_stat.happiness = 7'd70; dut.u_stat.hunger = 7'd70; dut.u_stat.health = 7'd50; wait_cycles(3);
        go_menu(`MENU_LIGHT); clr_sfx; press(`BTN_C);
        chk("Lights Off -> SLEEP", game_state, `ST_SLEEP); chk("sleep emotion", emotion, `EMO_SLEEPY);
        wait_cycles(20); chk("sleep sfx once", sfx_cnt[`SFX_SLEEP], 1);
        // Feed/Play ใช้ไม่ได้ตอนหลับ
        go_menu(`MENU_FEED); clr_sfx; press(`BTN_C);
        chk_range("sleep: feed disabled", hunger, 69, 70); chk("sleep: no EAT sfx", sfx_cnt[`SFX_EAT], 0);
        chk("sleep: no anim", anim_id, `ANIM_IDLE);
        go_menu(`MENU_PLAY); press(`BTN_C); chk_range("sleep: play disabled", happiness, 69, 70);
        go_menu(`MENU_MED); press(`BTN_C); chk_range("sleep: medicine works", health, 74, 75);
        go_menu(`MENU_LIGHT); press(`BTN_C); chk("sleep: Lights Off again does nothing", game_state, `ST_SLEEP);
        shake(`SHAKE_L1, 7'd10); chk("sleep: L1 does not wake", game_state, `ST_SLEEP);
        wake_events = 0;
        shake(`SHAKE_L2, 7'd10); chk("Lights-Off sleep: L2 wakes", game_state, `ST_AWAKE);
        wait_cycles(30); chk("stays awake after waking (no flicker)", game_state, `ST_AWAKE);
        chk("exactly one wake event", wake_events, 1);
        chk("awake emotion", emotion, `EMO_HAPPY);

        // เขย่าแรง (L3) ตอนหลับ = นับเป็น L2 ไม่มึน
        go_menu(`MENU_LIGHT); press(`BTN_C); chk("back to SLEEP", game_state, `ST_SLEEP);
        shake(`SHAKE_L3, 7'd10);
        chk("L3 while asleep counts as L2 (wakes)", game_state, `ST_AWAKE); chk("L3 while asleep: no dizzy", dizzy_active, 0);

        // ปิดไฟตอน Happiness ต่ำ แล้วเขย่าจน Happiness ยัง <= 25 : ไม่ตื่น (กันตื่น-หลับซ้ำ)
        @(negedge clk); dut.u_stat.happiness = 7'd40; wait_cycles(3);
        go_menu(`MENU_LIGHT); press(`BTN_C); chk("SLEEP (lights off, happy 40)", game_state, `ST_SLEEP);
        @(negedge clk); dut.u_stat.happiness = 7'd15; wait_cycles(3);
        wake_events = 0; shake(`SHAKE_L2, 7'd5);
        chk("lights-off sleeper still <=25 stays asleep", game_state, `ST_SLEEP);
        shake(`SHAKE_L2, 7'd20); shake(`SHAKE_L2, 7'd20);
        chk("now sleepy-type: not woken by shake alone at ~60", game_state, `ST_SLEEP);
        @(negedge clk); dut.u_stat.happiness = 7'd79; wait_cycles(3);
        chk("sleepy-type does not wake at 79", game_state, `ST_SLEEP);
        shake(`SHAKE_L2, 7'd10);
        chk("sleepy-type wakes at >=80", game_state, `ST_AWAKE);
        chk("only one wake in this sequence", wake_events, 1);
        wait_sec(1);

        // ================================================= 6) หลับเอง (Happiness <= 25) แล้วเขย่าจน 80
        // 26..79 ต้องไม่หลับ ไม่วนหลับ-ตื่น
        @(negedge clk); dut.u_stat.happiness = 7'd40; dut.u_stat.hunger = 7'd90; dut.u_stat.health = 7'd90; wait_cycles(3);
        sleep_events = 0; wake_events = 0;
        wait_sec(5); chk("happiness 26..79 does not auto-sleep", game_state, `ST_AWAKE);
        @(negedge clk); dut.u_stat.happiness = 7'd26; wait_cycles(5); chk("26 does not sleep", game_state, `ST_AWAKE);
        clr_sfx;
        @(negedge clk); dut.u_stat.happiness = 7'd25; wait_cycles(10);
        chk("25 -> auto SLEEP", game_state, `ST_SLEEP); chk("auto-sleep sfx", sfx_cnt[`SFX_SLEEP], 1);
        chk("auto sleep emotion SLEEPY", emotion, `EMO_SLEEPY);
        shake(`SHAKE_L1, 7'd10); chk("sleepy: L1 no effect", game_state, `ST_SLEEP);
        for (i = 0; i < 5; i = i + 1) shake(`SHAKE_L2, 7'd10);            // 25 + 50 = 75
        chk_range("sleepy: happiness rises with shakes", happiness, 74, 75);
        chk("sleepy: still asleep at 75", game_state, `ST_SLEEP);
        shake(`SHAKE_L2, 7'd10);                                          // 85
        chk("sleepy: wakes at >= 80", game_state, `ST_AWAKE);
        wait_sec(3); chk("no re-sleep after wake", game_state, `ST_AWAKE);
        chk("one sleep + one wake", sleep_events, 1); chk("one wake", wake_events, 1);

        // ================================================= 7) นับถอยหลังวิกฤต (เริ่ม/หยุด)
        @(negedge clk); dut.u_stat.happiness = 7'd80; dut.u_stat.hunger = 7'd80; dut.u_stat.health = 7'd80; wait_cycles(3);
        @(negedge clk); dut.u_stat.hunger = 7'd15; wait_cycles(10);
        chk("hunger 15 -> critical_active", critical_active, 1); chk("warn_en follows critical", warn_en, 1);
        wait_sec(5);
        chk_range("countdown running", countdown_sec, 23, 26);
        // Feed ให้ทุก stat >= 20 ก่อนหมดเวลา -> หยุดและรีเซ็ต
        go_menu(`MENU_FEED); press(`BTN_C); wait_cycles(10);
        chk("rescued: critical off", critical_active, 0); chk("rescued: warn off", warn_en, 0);
        chk("rescued: countdown back to 30", countdown_sec, 30); chk("rescued: still AWAKE", game_state, `ST_AWAKE);
        wait_sec(3);

        // ================================================= 8) ICU ครบ 3 ข้อ รอด
        @(negedge clk); dut.u_stat.hunger = 7'd15; wait_cycles(10);
        chk("critical again", critical_active, 1);
        wait_state(`ST_ICU, 33 * SEC);
        chk("countdown 0 -> ICU", game_state, `ST_ICU);
        chk("heartbeat in ICU", heartbeat_en, 1); chk("warn off in ICU", warn_en, 0); chk("critical_active off in ICU", critical_active, 0);
        chk("ICU round 0", icu_round, 0);
        wait_cycles(20);
        // ตอบข้อ 1..3 ให้ถูก
        for (k = 0; k < 3; k = k + 1) begin
            chk("ICU round index", icu_round, k);
            solve_sw(1); wait_cycles(4); press(`BTN_C); wait_cycles(20);
        end
        chk("3 correct -> AWAKE", game_state, `ST_AWAKE);
        chk_range("revive: hunger raised to 50", hunger, 50, 51);
        if (happiness < 50 || health < 50) begin errors = errors + 1; $display("FAIL revive: happy=%0d health=%0d", happiness, health); end
        chk("revive: countdown back", countdown_sec, 30); chk("revive: not critical", critical_active, 0);
        chk("survive: heartbeat off", heartbeat_en, 0);
        wait_cycles(SEC); chk("after rescue sfx CORRECT seen", (sfx_cnt[`SFX_CORRECT] >= 3), 1);
        chk("after rescue sfx SURVIVE seen", (sfx_cnt[`SFX_SURVIVE] >= 1), 1);
        wait_sec(2); chk("stays AWAKE after rescue", game_state, `ST_AWAKE);

        // ================================================= 9) หลับอยู่แล้วเข้า ICU ตรง + ตอบผิดตาย
        @(negedge clk); dut.u_stat.happiness = 7'd70; dut.u_stat.hunger = 7'd70; dut.u_stat.health = 7'd70; wait_cycles(3);
        go_menu(`MENU_LIGHT); press(`BTN_C); chk("sleeping", game_state, `ST_SLEEP);
        wake_events = 0; sleep_to_icu = 0;
        @(negedge clk); dut.u_stat.health = 7'd0; wait_cycles(10);
        chk("stat = 0 while asleep -> ICU directly", game_state, `ST_ICU);
        chk("SLEEP -> ICU transition happened", sleep_to_icu, 1); chk("did not wake first", wake_events, 0);
        wait_cycles(20);
        solve_sw(1); press(`BTN_C); wait_cycles(20);          // ข้อ 1 ถูก
        chk("one correct, round 1", icu_round, 1); chk("still in ICU", game_state, `ST_ICU);
        clr_sfx; solve_sw(0); press(`BTN_C); wait_cycles(20); // ข้อ 2 ผิด
        chk("wrong answer -> DEAD", game_state, `ST_DEAD);
        chk("WRONG sfx", sfx_cnt[`SFX_WRONG], 1);
        wait_sec(1); chk("DIE sfx follows", sfx_cnt[`SFX_DIE], 1);
        chk("dead: heartbeat off", heartbeat_en, 0);
        // ตายแล้วปุ่มอื่นไม่ทำอะไร
        press(`BTN_U); press(`BTN_L); press(`BTN_R); press(`BTN_D);
        chk("DEAD ignores other buttons", game_state, `ST_DEAD);
        shake(`SHAKE_L3, 7'd10); chk("DEAD ignores shake", game_state, `ST_DEAD);

        // ================================================= 10) New Game (Game Reset)
        press(`BTN_C);
        chk("DEAD -> TITLE", game_state, `ST_TITLE);
        chk("new game: hunger", hunger, 80); chk("new game: happiness", happiness, 80); chk("new game: health", health, 80);
        chk("new game: age", age_days, 0); chk("new game: color pink", pet_color, `COLOR_PINK);
        chk("new game: name default", name_chars[4:0], 13); chk("new game: menu FEED", menu_sel, `MENU_FEED);
        chk("new game: not critical", critical_active, 0); chk("new game: countdown", countdown_sec, 30);
        start_game; chk("second game reaches AWAKE", game_state, `ST_AWAKE);
        wait_cycles(20); chk("second game starts clean (no stray ICU)", game_state, `ST_AWAKE);

        // ================================================= 11) fast_mode และ hungry beep
        btn_level[`BTN_U] = 1; wait_cycles(5); chk("AWAKE + BTNU -> fast_mode", fast_mode, 1);
        btn_level[`BTN_U] = 0; wait_cycles(5); chk("release BTNU -> normal", fast_mode, 0);
        // BTNU ค้างแล้วเวลาเดิน 20 เท่า: Hunger -1 ทุก 6 tick = 0.3 วินาทีจริง
        @(negedge clk); dut.u_stat.hunger = 7'd90; dut.u_stat.happiness = 7'd90; dut.u_stat.health = 7'd90; wait_cycles(3);
        btn_level[`BTN_U] = 1; wait_sec(3); btn_level[`BTN_U] = 0; wait_cycles(10);
        chk_range("BTNU 3 s ~= 60 game ticks -> hunger -10", hunger, 78, 82);
        chk("age +1 day after 60 ticks", (age_days >= 1), 1);

        // ร้องหิว: อารมณ์เปลี่ยนเป็น Hungry 1 ครั้ง + ซ้ำทุก 10 วินาที
        clr_sfx; @(negedge clk); dut.u_stat.hunger = 7'd45; dut.u_stat.happiness = 7'd90; dut.u_stat.health = 7'd90; wait_cycles(3);
        wait_sec(2); chk("emotion HUNGRY", emotion, `EMO_HUNGRY);
        chk("hungry sfx on emotion change", sfx_cnt[`SFX_HUNGRY], 1);
        wait_sec(22);
        chk_range("hungry sfx repeats every ~10 s", sfx_cnt[`SFX_HUNGRY], 3, 4);

        // ================================================= 12) System Reset กลางเกม
        reset_system;
        chk("System Reset -> TITLE", game_state, `ST_TITLE); chk("System Reset stats", hunger, 80);

        if (errors == 0) $display("PASS: tb_game_core (full game flow)");
        else             $display("FAIL: tb_game_core errors=%0d", errors);
        $finish;
    end
endmodule
`default_nettype wire
