// =============================================================================
// tb_frame_dump.v  —  จำลอง video_top 1 เฟรม แล้วเซฟเป็นรูป build/frame.ppm  (โค้ดกลาง)
// -----------------------------------------------------------------------------
// ใช้ให้ Kanyapetch (M2) ดูหน้าจอได้โดยไม่ต้องมีบอร์ดและจอ
// รัน:   ./sim/run.sh sim/m2_video/tb_frame_dump.v +state=2 +emo=0 +color=1
// เปิด build/frame.ppm ด้วย GIMP / IrfanView / VS Code (ส่วนขยาย PPM) / แปลงเป็น PNG:
//        python3 -c "from PIL import Image; Image.open('build/frame.ppm').save('build/frame.png')"
// plusargs (ไม่ใส่ = ค่าเริ่มต้น):
//   +state=N  game_state (0 TITLE,1 SETUP,2 AWAKE,3 SLEEP,4 ICU,5 DEAD)   ค่าเริ่ม 2
//   +emo=N    emotion    ค่าเริ่ม 0      +color=N  pet_color  ค่าเริ่ม 0
//   +anim=N   anim_id    ค่าเริ่ม 0      +temp=N   temp_level ค่าเริ่ม 0
//   +menu=N   menu_sel   ค่าเริ่ม 0      +crit=1   critical_active
//   +frames=N จำนวนเฟรมที่ข้ามก่อนเก็บ (ไว้ดู animation เฟรมหลังๆ) ค่าเริ่ม 0
// อาศัยข้อตกลงเวลาใน video_top.v: vsync เริ่มที่ต้นบรรทัด 490 และนอกภาพเป็นสีดำ
// ภาพที่ได้อาจเลื่อนไปทางขวา 1-3 พิกเซลตาม pipeline ของ renderer (ปกติ)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_frame_dump;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    wire pix_ce, tick_1khz, tick_10hz, tick_1hz, game_tick, hw_blink;
    reg override_blink = 0;
    reg blink_value = 0;
    wire blink = override_blink ? blink_value : hw_blink;
    clock_tick_gen #(.CLK_HZ(`CLK_HZ)) u_ticks (
        .clk(clk), .rst(rst), .fast_mode(1'b0),
        .pix_ce(pix_ce), .tick_1khz(tick_1khz), .tick_10hz(tick_10hz),
        .tick_1hz(tick_1hz), .game_tick(game_tick), .blink(hw_blink)
    );

    // ---- สถานะเกมที่จะวาด
    reg [`ST_W-1:0]    game_state  = `ST_AWAKE;
    reg                setup_phase = `SETUP_NAME;
    reg [`STAT_W-1:0]  hunger      = 7'd75;
    reg [`STAT_W-1:0]  happiness   = 7'd40;
    reg [`STAT_W-1:0]  health      = 7'd15;
    reg [`EMO_W-1:0]   emotion     = `EMO_HAPPY;
    reg [`MENU_W-1:0]  menu_sel    = `MENU_FEED;
    reg [`COLOR_W-1:0] pet_color   = `COLOR_PINK;
    reg [`NAME_W-1:0]  name_chars  = {5'd0, 5'd9, 5'd8, 5'd3, 5'd15, 5'd13}; // "MOCHI "
    reg [2:0]          name_cursor = 3'd2;
    reg [`ANIM_W-1:0]  anim_id     = `ANIM_IDLE;
    reg                dizzy_active = 1'b0;
    reg [`TLVL_W-1:0]  temp_level  = `TEMP_NORMAL;
    reg                critical_active = 1'b0;
    reg [5:0]          countdown_sec = 6'd27;
    reg [13:0]         age_days    = 14'd12;
    reg [1:0]          icu_round   = 2'd1;
    reg [1:0]          expr_nvars  = 2'd2;
    reg [`VAR_W-1:0]   expr_v0 = 4'd3, expr_v1 = 4'd7, expr_v2 = 4'd0;
    reg [`OP_W-1:0]    expr_op1 = `OP_AND, expr_op2 = `OP_AND;
    reg                expr_target = 1'b1;
    reg [15:0]         sw = 16'h0088;

    wire [3:0] vga_r, vga_g, vga_b;
    wire       vga_hs, vga_vs;

    video_top dut (
        .clk(clk), .rst(rst), .pix_ce(pix_ce), .blink(blink),
        .game_state(game_state), .setup_phase(setup_phase),
        .hunger(hunger), .happiness(happiness), .health(health),
        .emotion(emotion), .menu_sel(menu_sel), .pet_color(pet_color),
        .name_chars(name_chars), .name_cursor(name_cursor),
        .anim_id(anim_id), .dizzy_active(dizzy_active), .temp_level(temp_level),
        .critical_active(critical_active), .countdown_sec(countdown_sec),
        .age_days(age_days), .icu_round(icu_round),
        .expr_nvars(expr_nvars), .expr_v0(expr_v0), .expr_v1(expr_v1), .expr_v2(expr_v2),
        .expr_op1(expr_op1), .expr_op2(expr_op2), .expr_target(expr_target),
        .sw(sw),
        .vga_r(vga_r), .vga_g(vga_g), .vga_b(vga_b), .vga_hs(vga_hs), .vga_vs(vga_vs)
    );

    // Capture the actual RGB output at each pix_ce, before counter update.
    // The three-clock renderer pipeline is settled by then (pixel lasts four clocks).
    integer fd, x, y, v, skip_frames, f;
    task wait_pix;
        begin
            @(posedge clk);
            while (!pix_ce) @(posedge clk);
        end
    endtask
    initial begin
        if ($value$plusargs("state=%d", v)) game_state = v;
        if ($value$plusargs("setup=%d", v)) setup_phase = v;
        if ($value$plusargs("hunger=%d", v)) hunger = v;
        if ($value$plusargs("happiness=%d", v)) happiness = v;
        if ($value$plusargs("health=%d", v)) health = v;
        if ($value$plusargs("emo=%d", v)) emotion = v;
        if ($value$plusargs("menu=%d", v)) menu_sel = v;
        if ($value$plusargs("color=%d", v)) pet_color = v;
        if ($value$plusargs("name=%d", v)) name_chars = v;
        if ($value$plusargs("cursor=%d", v)) name_cursor = v;
        if ($value$plusargs("anim=%d", v)) anim_id = v;
        if ($value$plusargs("temp=%d", v)) temp_level = v;
        if ($value$plusargs("crit=%d", v)) critical_active = v;
        if ($value$plusargs("countdown=%d", v)) countdown_sec = v;
        if ($value$plusargs("age=%d", v)) age_days = v;
        if ($value$plusargs("round=%d", v)) icu_round = v;
        if ($value$plusargs("nvars=%d", v)) expr_nvars = v;
        if ($value$plusargs("v0=%d", v)) expr_v0 = v;
        if ($value$plusargs("v1=%d", v)) expr_v1 = v;
        if ($value$plusargs("v2=%d", v)) expr_v2 = v;
        if ($value$plusargs("op1=%d", v)) expr_op1 = v;
        if ($value$plusargs("op2=%d", v)) expr_op2 = v;
        if ($value$plusargs("target=%d", v)) expr_target = v;
        if ($value$plusargs("sw=%d", v)) sw = v;
        dizzy_active = (emotion == `EMO_DIZZY);
        if ($value$plusargs("dizzy=%d", v)) dizzy_active = v;
        if ($value$plusargs("blink=%d", v)) begin override_blink = 1; blink_value = v; end
        if (!$value$plusargs("frames=%d", skip_frames)) skip_frames = 0;
        if (skip_frames < 0 || skip_frames > 120) $fatal(1,"frames must be 0..120");
        repeat (10) @(negedge clk);
        rst = 0;
        // Start after a complete frame so the state snapshot has settled.
        for (f=0; f<=skip_frames; f=f+1)
            for (x=0; x<800*525; x=x+1) wait_pix;
        fd = $fopen("frame.ppm", "w");
        if (fd == 0) $fatal(1,"Cannot create frame.ppm");
        $fwrite(fd,"P3\n640 480\n255\n");
        for (y=0; y<525; y=y+1) begin
            for (x=0; x<800; x=x+1) begin
                wait_pix;
                if (dut.hcount !== x[9:0] || dut.vcount !== y[9:0]) $fatal(1,"Capture raster mismatch");
                if (vga_hs !== (!(x>=656 && x<752))) $fatal(1,"HSYNC misaligned at %0d,%0d",x,y);
                if (vga_vs !== (!(y>=490 && y<492))) $fatal(1,"VSYNC misaligned at %0d,%0d",x,y);
                if ((^{vga_r,vga_g,vga_b}) === 1'bx) $fatal(1,"Unknown RGB; check ROM files");
                if (x<640 && y<480) $fwrite(fd,"%0d %0d %0d\n",vga_r*17,vga_g*17,vga_b*17);
                else if ({vga_r,vga_g,vga_b} !== 12'h000) $fatal(1,"Nonblack blanking");
            end
        end
        $fclose(fd);
        $display("PASS tb_frame_dump: 640x480 RGB444; synced and blanked");
        $finish;
    end
    initial begin
        #2100000000;
        $fatal(1,"Frame dump timeout");
    end
endmodule
`default_nettype wire
