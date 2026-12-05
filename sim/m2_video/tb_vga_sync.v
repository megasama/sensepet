`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module tb_vga_sync;
    reg clk=0, rst=1;
    always #5 clk=~clk;
    reg [1:0] div=0;
    always @(posedge clk) if(rst) div<=0; else div<=div+1'b1;
    wire pix_ce=(div==3);
    wire [9:0] hcount,vcount;
    wire hsync,vsync,active,frame_end;
    vga_sync dut(.clk(clk),.rst(rst),.pix_ce(pix_ce),.hcount(hcount),.vcount(vcount),.hsync(hsync),.vsync(vsync),.active(active),.frame_end(frame_end));
    integer x=0,y=0,pixels=0,hs_low=0,vs_low=0,visible=0,frames=0;
    initial begin
        repeat(4) @(negedge clk);rst=0;
        while(frames<2) begin
            @(posedge clk);
            if(hcount !== x[9:0] || vcount !== y[9:0]) $fatal(1,"Counter mismatch at %0d,%0d",x,y);
            if(hsync !== (!(x>=656 && x<752))) $fatal(1,"HSYNC mismatch");
            if(vsync !== (!(y>=490 && y<492))) $fatal(1,"VSYNC mismatch");
            if(active !== (x<640 && y<480)) $fatal(1,"Active mismatch");
            if(frame_end !== (pix_ce && x==799 && y==524)) $fatal(1,"Frame end mismatch");
            if(pix_ce) begin
                pixels=pixels+1;
                if(!hsync) hs_low=hs_low+1;
                if(!vsync) vs_low=vs_low+1;
                if(active) visible=visible+1;
                if(x==799) begin
                    x=0;
                    if(y==524) begin
                        y=0;frames=frames+1;
                        if(pixels!=420000 || hs_low!=50400 || vs_low!=1600 || visible!=307200) $fatal(1,"Frame total mismatch");
                        pixels=0;hs_low=0;vs_low=0;visible=0;
                    end else y=y+1;
                end else x=x+1;
            end
        end
        $display("PASS tb_vga_sync: 2 frames, 800x525, 96x2 sync, 640x480 active, pix_ce hold");$finish;
    end
    initial begin #40000000; $fatal(1,"Timeout"); end
endmodule
`default_nettype wire
