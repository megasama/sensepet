// 640x480 nominal 60Hz at 25MHz pixel enable (59.52Hz actual).
// All logic in 100MHz domain; counts advance only on pix_ce.
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module vga_sync (
    input wire clk, rst, pix_ce,
    output reg [9:0] hcount, vcount,
    output wire hsync, vsync, active, frame_end
);
    always @(posedge clk) begin
        if (rst) begin hcount <= 0; vcount <= 0; end
        else if (pix_ce) begin
            if (hcount == 10'd799) begin
                hcount <= 0;
                if (vcount == 10'd524) vcount <= 0;
                else vcount <= vcount + 1'b1;
            end else hcount <= hcount + 1'b1;
        end
    end
    assign hsync = !(hcount >= 656 && hcount < 752);
    assign vsync = !(vcount >= 490 && vcount < 492);
    assign active = hcount < 640 && vcount < 480;
    assign frame_end = pix_ce && hcount == 799 && vcount == 524;
endmodule
`default_nettype wire
