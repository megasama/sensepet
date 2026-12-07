// tb_stat_engine: อัตราลด, ขอบ 0/100, feed ตอน 95, ลด+feed พร้อมกัน, sleep, hot, shake, revive, age
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module tb_stat_engine;
    reg clk = 0; always #5 clk = ~clk;
    reg rst = 1, game_rst = 0, game_tick = 0, run_en = 1, sleeping = 0, hot = 0;
    reg cmd_feed = 0, cmd_play = 0, cmd_med = 0, cmd_shake2 = 0, cmd_shake3 = 0, cmd_revive = 0;
    reg [6:0] shake_amt = 7'd10;
    wire [6:0] hunger, happiness, health;
    wire [13:0] age_days;
    wire any_zero, any_crit;

    stat_engine dut (.clk(clk), .rst(rst), .game_rst(game_rst), .game_tick(game_tick),
        .run_en(run_en), .sleeping(sleeping), .hot(hot),
        .cmd_feed(cmd_feed), .cmd_play(cmd_play), .cmd_med(cmd_med),
        .cmd_shake2(cmd_shake2), .cmd_shake3(cmd_shake3), .cmd_revive(cmd_revive),
        .shake_amt(shake_amt), .hunger(hunger), .happiness(happiness), .health(health),
        .age_days(age_days), .any_zero(any_zero), .any_crit(any_crit));

    integer errors = 0, n;
    task chk; input [255:0] name; input integer got; input integer exp;
        begin if (got !== exp) begin errors = errors + 1; $display("FAIL %0s: got %0d expected %0d", name, got, exp); end end
    endtask
    task ticks; input integer k; integer j;
        begin for (j = 0; j < k; j = j + 1) begin
            @(posedge clk); game_tick <= 1; @(posedge clk); game_tick <= 0; @(posedge clk); end end
    endtask
    task pulse_cmd; input integer which; // 0 feed 1 play 2 med 3 sh2 4 sh3 5 revive
        begin @(posedge clk);
            cmd_feed <= (which==0); cmd_play <= (which==1); cmd_med <= (which==2);
            cmd_shake2 <= (which==3); cmd_shake3 <= (which==4); cmd_revive <= (which==5);
            @(posedge clk);
            cmd_feed <= 0; cmd_play <= 0; cmd_med <= 0; cmd_shake2 <= 0; cmd_shake3 <= 0; cmd_revive <= 0;
            @(posedge clk); #1; end
    endtask
    task fresh; begin
        @(posedge clk); game_rst <= 1; @(posedge clk); game_rst <= 0; @(posedge clk);
        sleeping = 0; hot = 0; run_en = 1; #1; end
    endtask

    initial begin
        repeat (3) @(posedge clk); rst <= 0; @(posedge clk); #1;
        chk("init hunger", hunger, 80); chk("init happy", happiness, 80); chk("init health", health, 80);
        chk("init age", age_days, 0);

        // ---- อัตราลดตามเวลา
        ticks(5);  chk("hunger after 5 ticks", hunger, 80);
        ticks(1);  chk("hunger after 6 ticks", hunger, 79);
        chk("happy after 6 ticks", happiness, 80);
        ticks(2);  chk("happy after 8 ticks", happiness, 79);
        chk("health untouched", health, 80);

        // ---- ไม่ลดตอน run_en = 0 (TITLE/SETUP/ICU/DEAD)
        fresh; run_en = 0; ticks(50);
        chk("no decay when !run_en hunger", hunger, 80); chk("no decay when !run_en happy", happiness, 80);
        run_en = 1;

        // ---- feed ที่ 95 ได้ 100 (ไม่ใช่ 115) ; macro SAT_ADD ก็ต้องได้เท่ากัน
        fresh; dut.hunger = 7'd95; pulse_cmd(0);
        chk("feed at 95 -> 100", hunger, 100);
        chk("SAT_ADD(95,20)", `SAT_ADD(7'd95, `FEED_AMT), 100);
        chk("SAT_SUB(5,10)",  `SAT_SUB(7'd5, 7'd10), 0);
        fresh; dut.health = 7'd90; pulse_cmd(2); chk("med at 90 -> 100", health, 100);
        fresh; pulse_cmd(1); chk("play at 80 -> 95", happiness, 95);

        // ---- ลดตามเวลา + feed ในรอบเดียวกันต้องไม่หาย
        fresh; dut.hunger = 7'd70; dut.c_hun = 4'd5;
        @(posedge clk); game_tick <= 1; cmd_feed <= 1; @(posedge clk); game_tick <= 0; cmd_feed <= 0; @(posedge clk); #1;
        chk("decay+feed same cycle 70-1+20", hunger, 89);

        // ---- ขอบล่าง: 0 ลบแล้วต้องไม่วนเป็น 127
        fresh; dut.hunger = 7'd0; dut.c_hun = 4'd5; ticks(1);
        chk("hunger floor 0", hunger, 0);
        chk("any_zero flag", any_zero, 1);

        // ---- flag วิกฤต
        fresh; dut.hunger = 7'd19; #1; chk("crit at 19", any_crit, 1);
        dut.hunger = 7'd20; #1;        chk("not crit at 20", any_crit, 0);
        dut.health = 7'd1;  #1;        chk("crit at 1", any_crit, 1); chk("not zero at 1", any_zero, 0);

        // ---- Health ลดเมื่อ Hunger < 20
        fresh; dut.hunger = 7'd15; dut.happiness = 7'd80; ticks(4);
        chk("health -1 per 4 ticks when hunger<20", health, 79);
        fresh; dut.happiness = 7'd15; ticks(4);
        chk("health -1 per 4 ticks when happy<20", health, 79);

        // ---- หลับ: Hunger ช้าลงครึ่ง, Happiness ไม่ลด, Health +1 ทุก 10 tick
        fresh; sleeping = 1; dut.health = 7'd60; ticks(24);
        chk("sleep hunger -2 per 24 ticks", hunger, 78);
        chk("sleep happiness unchanged", happiness, 80);
        chk("sleep health +2 per 24 ticks", health, 62);

        // ---- ร้อน: Happiness -1/5 tick (เพิ่มจากปกติ -1/8) ; Health -1/10 tick
        fresh; hot = 1; ticks(40);
        chk("hot happiness 80-5(normal)-8(hot)", happiness, 67);
        chk("hot health -4 per 40 ticks", health, 76);
        fresh; hot = 1; sleeping = 1; ticks(40);
        chk("hot+sleep: happiness protected", happiness, 80);

        // ---- shake
        fresh; shake_amt = 7'd12; pulse_cmd(3); chk("shake L2 +12", happiness, 92);
        fresh; pulse_cmd(4); chk("shake L3 happy -10", happiness, 70); chk("shake L3 health -5", health, 75);
        fresh; dut.happiness = 7'd4; dut.health = 7'd3; pulse_cmd(4);
        chk("shake L3 floor happy", happiness, 0); chk("shake L3 floor health", health, 0);
        fresh; dut.happiness = 7'd95; shake_amt = 7'd20; pulse_cmd(3); chk("shake L2 cap 100", happiness, 100);

        // ---- revive: ค่า < 50 -> 50, ค่า >= 50 ไม่แตะ
        fresh; dut.hunger = 7'd0; dut.happiness = 7'd30; dut.health = 7'd70; pulse_cmd(5);
        chk("revive hunger 0->50", hunger, 50); chk("revive happy 30->50", happiness, 50);
        chk("revive health 70 stays", health, 70);
        fresh; dut.health = 7'd49; pulse_cmd(5); chk("revive 49->50", health, 50);

        // ---- age
        fresh; ticks(59); chk("age before 60 ticks", age_days, 0);
        ticks(1);         chk("age after 60 ticks", age_days, 1);
        ticks(60);        chk("age after 120 ticks", age_days, 2);
        fresh; dut.age_days = 14'd9999; ticks(60); chk("age saturates 9999", age_days, 9999);

        // ---- Game Reset คืนค่าเริ่มต้นทั้งหมด
        dut.hunger = 7'd5; dut.happiness = 7'd6; dut.health = 7'd7; dut.age_days = 14'd77;
        fresh;
        chk("game_rst hunger", hunger, 80); chk("game_rst happy", happiness, 80);
        chk("game_rst health", health, 80); chk("game_rst age", age_days, 0);

        if (errors == 0) $display("PASS: tb_stat_engine");
        else             $display("FAIL: tb_stat_engine errors=%0d", errors);
        $finish;
    end
endmodule
`default_nettype wire
