// tb_emotion_logic: ไล่ทุกชุดเงื่อนไข (sick/dizzy/hungry/sleeping/hot) เทียบกับตัวตรวจแยก
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module tb_emotion_logic;
    reg  [6:0] hunger, health;
    reg        hot, dizzy, sleeping;
    wire [2:0] emo1, emo0;
    emotion_logic #(.HOT_IS_SICK(1)) d1 (.hunger(hunger), .health(health), .hot(hot),
        .dizzy_active(dizzy), .sleeping(sleeping), .emotion(emo1));
    emotion_logic #(.HOT_IS_SICK(0)) d0 (.hunger(hunger), .health(health), .hot(hot),
        .dizzy_active(dizzy), .sleeping(sleeping), .emotion(emo0));

    integer errors = 0, i, hv, lv;
    reg [2:0] exp1, exp0;
    reg sick1, sick0, hungry;

    initial begin
        // hunger/health ทดสอบที่ขอบ 49/50 ; ทุกชุดของ hot,dizzy,sleeping
        for (hv = 0; hv < 2; hv = hv + 1)
        for (lv = 0; lv < 2; lv = lv + 1)
        for (i = 0; i < 8; i = i + 1) begin
            hunger   = hv ? 7'd50 : 7'd49;
            health   = lv ? 7'd50 : 7'd49;
            hot      = i[0]; dizzy = i[1]; sleeping = i[2];
            #1;
            hungry = (hunger < 50);
            sick1  = (health < 50) || hot;
            sick0  = (health < 50);
            exp1 = sick1 ? `EMO_SICK : dizzy ? `EMO_DIZZY : hungry ? `EMO_HUNGRY : sleeping ? `EMO_SLEEPY : `EMO_HAPPY;
            exp0 = sick0 ? `EMO_SICK : dizzy ? `EMO_DIZZY : hungry ? `EMO_HUNGRY : sleeping ? `EMO_SLEEPY : `EMO_HAPPY;
            if (emo1 !== exp1) begin errors = errors + 1; $display("FAIL(HOT_IS_SICK=1) h=%0d l=%0d hot=%b dz=%b sl=%b got=%0d exp=%0d", hunger, health, hot, dizzy, sleeping, emo1, exp1); end
            if (emo0 !== exp0) begin errors = errors + 1; $display("FAIL(HOT_IS_SICK=0) h=%0d l=%0d hot=%b dz=%b sl=%b got=%0d exp=%0d", hunger, health, hot, dizzy, sleeping, emo0, exp0); end
        end
        // ตัวอย่างตายตัวจาก Proposal
        hunger = 7'd80; health = 7'd80; hot = 0; dizzy = 0; sleeping = 0; #1;
        if (emo1 !== `EMO_HAPPY) begin errors = errors + 1; $display("FAIL: default should be Happy"); end
        dizzy = 1; hunger = 7'd10; #1;
        if (emo1 !== `EMO_DIZZY) begin errors = errors + 1; $display("FAIL: Dizzy must beat Hungry"); end
        health = 7'd10; #1;
        if (emo1 !== `EMO_SICK) begin errors = errors + 1; $display("FAIL: Sick must beat Dizzy"); end
        health = 7'd80; dizzy = 0; sleeping = 1; #1;
        if (emo1 !== `EMO_HUNGRY) begin errors = errors + 1; $display("FAIL: Hungry must beat Sleepy"); end
        if (errors == 0) $display("PASS: tb_emotion_logic (32 combos x 2 modes + priority examples)");
        else             $display("FAIL: tb_emotion_logic errors=%0d", errors);
        $finish;
    end
endmodule
`default_nettype wire
