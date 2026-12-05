`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
// 128 ASCII glyphs x 8 rows. Bit 7 is leftmost pixel.
module font_rom(input wire clk, input wire [9:0] addr, output reg [7:0] data);
    (* rom_style = "block" *) reg [7:0] rom [0:1023];
    initial $readmemh("sensepet_font.mem", rom);
    always @(posedge clk) data <= rom[addr];
endmodule
`default_nettype wire
