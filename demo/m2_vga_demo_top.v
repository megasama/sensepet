// Optional M2-only hardware fixture. NOT the group's sensepet_top.
// SW[2:0] state; SW[5:3] emotion; SW[7:6] color; SW[10:8] anim;
// SW11 critical; SW12 setup_phase; SW[14:13] temperature (0,1,2).
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module m2_vga_demo_top (
    input wire CLK100MHZ, CPU_RESETN,
    input wire [15:0] SW,
    output wire [3:0] VGA_R,VGA_G,VGA_B,
    output wire VGA_HS,VGA_VS
);
    wire clk=CLK100MHZ;
    wire rst,pix_ce,tick_1khz,tick_10hz,tick_1hz,game_tick,blink;
    reset_sync u_rst(.clk(clk),.rst_n_async(CPU_RESETN),.rst(rst));
    clock_tick_gen u_ticks(.clk(clk),.rst(rst),.fast_mode(1'b0),.pix_ce(pix_ce),.tick_1khz(tick_1khz),.tick_10hz(tick_10hz),.tick_1hz(tick_1hz),.game_tick(game_tick),.blink(blink));
    (* ASYNC_REG="TRUE" *) reg [15:0] sw1,sw2;
    always @(posedge clk) begin if(rst) begin sw1<=0;sw2<=0;end else begin sw1<=SW;sw2<=sw1;end end
    reg [2:0] menu_sel,cursor;
    reg [5:0] countdown;
    reg [13:0] age;
    reg [1:0] round_idx;
    always @(posedge clk) begin
        if(rst) begin menu_sel<=0;cursor<=0;countdown<=30;age<=0;round_idx<=0;end
        else if(tick_1hz) begin
            menu_sel<=(menu_sel==4)?0:menu_sel+1'b1;
            cursor<=(cursor==5)?0:cursor+1'b1;
            countdown<=(countdown==0)?6'd30:countdown-1'b1;
            age<=(age==9999)?0:age+1'b1;
            round_idx<=(round_idx==2)?0:round_idx+1'b1;
        end
    end
    wire [2:0] st=(sw2[2:0]>5)?3'd5:sw2[2:0];
    wire [2:0] emo=(sw2[5:3]>4)?3'd4:sw2[5:3];
    wire [1:0] temp=(sw2[14:13]>2)?2'd2:sw2[14:13];
    video_top u_video(.clk(clk),.rst(rst),.pix_ce(pix_ce),.blink(blink),
      .game_state(st),.setup_phase(sw2[12]),.hunger(sw2[11]?7'd10:7'd80),.happiness(7'd65),.health(7'd35),
      .emotion(emo),.menu_sel(menu_sel),.pet_color(sw2[7:6]),.name_chars({5'd0,5'd5,5'd19,5'd12,5'd21,5'd16}),.name_cursor(cursor),
      .anim_id(sw2[10:8]),.dizzy_active(emo==`EMO_DIZZY),.temp_level(temp),.critical_active(sw2[11]),.countdown_sec(countdown),.age_days(age),
      .icu_round(round_idx),.expr_nvars(2'd3),.expr_v0(4'd3),.expr_v1(4'd7),.expr_v2(4'd12),.expr_op1(`OP_AND),.expr_op2(`OP_XOR),.expr_target(1'b1),.sw(sw2),
      .vga_r(VGA_R),.vga_g(VGA_G),.vga_b(VGA_B),.vga_hs(VGA_HS),.vga_vs(VGA_VS));
endmodule
`default_nettype wire
