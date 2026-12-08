// =============================================================================
// tb_rgb_led_driver.v  —  เจ้าของ: Varakron (M4)
// -----------------------------------------------------------------------------
// Checks every row of the colour table in the M4 guide. For each case it
// watches 256 clocks (one PWM period) and counts how many cycles each channel
// is on: a lit channel must be on exactly its own duty (PWM_ON_R / _G / _B out
// of 256, read from the DUT's parameters), an unlit channel 0 cycles.
// Run: ./sim/run.sh sim/m4_temp_led/tb_rgb_led_driver.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_rgb_led_driver;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg [`EMO_W-1:0] emotion = `EMO_HAPPY;
    reg [`ST_W-1:0]  game_state = `ST_TITLE;
    reg              critical_active = 1'b0;
    reg              blink = 1'b0;
    wire [2:0]       led16_rgb, led17_rgb;

    rgb_led_driver dut (
        .clk(clk), .rst(rst),
        .emotion(emotion), .game_state(game_state),
        .critical_active(critical_active), .blink(blink),
        .led16_rgb(led16_rgb), .led17_rgb(led17_rgb)
    );

    integer errors = 0;
    integer n_cases = 0;

    // expected on-cycles per channel: ch 2 = R, 1 = G, 0 = B
    function integer duty(input integer ch);
        duty = (ch == 2) ? dut.PWM_ON_R : (ch == 1) ? dut.PWM_ON_G : dut.PWM_ON_B;
    endfunction

    // measure one PWM period, return which channels are lit and check the duty
    task measure(output [2:0] c16, output [2:0] c17);
        integer k, ch;
        integer on16 [0:2];
        integer on17 [0:2];
        begin
            for (ch = 0; ch < 3; ch = ch + 1) begin on16[ch] = 0; on17[ch] = 0; end
            repeat (4) @(posedge clk);            // let the registered output settle
            for (k = 0; k < 256; k = k + 1) begin
                @(posedge clk); #1;
                for (ch = 0; ch < 3; ch = ch + 1) begin
                    on16[ch] = on16[ch] + led16_rgb[ch];
                    on17[ch] = on17[ch] + led17_rgb[ch];
                end
            end
            for (ch = 0; ch < 3; ch = ch + 1) begin
                c16[ch] = (on16[ch] != 0);
                c17[ch] = (on17[ch] != 0);
                if ((on16[ch] != 0 && on16[ch] != duty(ch)) || (on17[ch] != 0 && on17[ch] != duty(ch))) begin
                    errors = errors + 1;
                    $display("FAIL: duty not %0d/256 (ch %0d: %0d, %0d)", duty(ch), ch, on16[ch], on17[ch]);
                end
            end
        end
    endtask

    task expect_case(input [`ST_W-1:0] st, input [`EMO_W-1:0] emo,
                     input crit, input blk,
                     input [2:0] exp16, input [2:0] exp17,
                     input [8*40-1:0] name);
        reg [2:0] got16, got17;
        begin
            game_state = st; emotion = emo; critical_active = crit; blink = blk;
            measure(got16, got17);
            n_cases = n_cases + 1;
            if (got16 !== exp16 || got17 !== exp17) begin
                errors = errors + 1;
                $display("FAIL: %0s  LD16=%b (exp %b)  LD17=%b (exp %b)",
                         name, got16, exp16, got17, exp17);
            end else begin
                $display("  ok  %-28s LD16=%b LD17=%b", name, got16, got17);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_rgb_led_driver.vcd");
        $dumpvars(0, tb_rgb_led_driver);

        repeat (5) @(posedge clk);
        rst = 1'b0;

        //            state       emotion      crit blink  LD16    LD17
        // ---- LD16 emotion colours while AWAKE
        expect_case(`ST_AWAKE, `EMO_HAPPY,  0, 0, 3'b010, 3'b000, "Awake Happy -> green");
        expect_case(`ST_AWAKE, `EMO_HUNGRY, 0, 0, 3'b110, 3'b000, "Awake Hungry -> yellow");
        expect_case(`ST_AWAKE, `EMO_SICK,   0, 0, 3'b101, 3'b000, "Awake Sick -> magenta");
        expect_case(`ST_AWAKE, `EMO_DIZZY,  0, 0, 3'b011, 3'b000, "Awake Dizzy -> cyan");
        expect_case(`ST_AWAKE, `EMO_SLEEPY, 0, 0, 3'b000, 3'b000, "Awake Sleepy -> off");

        // ---- sleep
        expect_case(`ST_SLEEP, `EMO_SLEEPY, 0, 0, 3'b000, 3'b001, "Sleep -> LD17 blue");
        expect_case(`ST_SLEEP, `EMO_HAPPY,  0, 0, 3'b000, 3'b001, "Sleep Happy -> LD16 off");

        // ---- critical: blinking red on LD17, LD16 keeps the emotion
        expect_case(`ST_AWAKE, `EMO_SICK,   1, 1, 3'b101, 3'b100, "Critical blink=1 -> red");
        expect_case(`ST_AWAKE, `EMO_SICK,   1, 0, 3'b101, 3'b000, "Critical blink=0 -> off");
        expect_case(`ST_SLEEP, `EMO_SLEEPY, 1, 1, 3'b000, 3'b100, "Sleep+Critical -> red wins");
        expect_case(`ST_SLEEP, `EMO_SLEEPY, 1, 0, 3'b000, 3'b000, "Sleep+Critical blink=0 off");

        // ---- ICU: white wins, LD16 keeps the emotion
        expect_case(`ST_ICU,   `EMO_SICK,   0, 0, 3'b101, 3'b111, "ICU -> white");
        expect_case(`ST_ICU,   `EMO_HUNGRY, 1, 1, 3'b110, 3'b111, "ICU+Critical -> white wins");

        // ---- title / setup / dead: everything off
        expect_case(`ST_TITLE, `EMO_HAPPY,  0, 0, 3'b000, 3'b000, "Title -> off");
        expect_case(`ST_SETUP, `EMO_HAPPY,  0, 0, 3'b000, 3'b000, "Setup -> off");
        expect_case(`ST_DEAD,  `EMO_SICK,   1, 1, 3'b000, 3'b000, "Dead -> off (even critical)");

        // ---- reset turns everything off
        game_state = `ST_ICU; rst = 1'b1;
        repeat (3) @(posedge clk); #1;
        if (led16_rgb !== 3'b000 || led17_rgb !== 3'b000) begin
            errors = errors + 1;
            $display("FAIL: reset should turn LEDs off");
        end
        rst = 1'b0;

        if (errors == 0) $display("PASS: tb_rgb_led_driver (%0d cases)", n_cases);
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
