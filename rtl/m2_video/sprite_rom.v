`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
// 32 possible poses x 32x32 pixels, packed address {pose,y,x}; 2-bit index.
module sprite_rom(input wire clk, input wire [14:0] addr, output reg [1:0] data);
    (* rom_style = "block" *) reg [1:0] rom [0:32767];
    initial $readmemh("sensepet_sprites.mem", rom);
    always @(posedge clk) data <= rom[addr];
endmodule
`default_nettype wire
