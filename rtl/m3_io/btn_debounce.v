`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module btn_debounce (
    input  wire clk,
    input  wire rst,
    input  wire tick_1khz,
    input  wire btn_raw,
    output reg  btn_level,
    output reg  btn_pulse
);
    reg sync0, sync1;
    always @(posedge clk) begin
        if (rst) begin
            sync0 <= 1'b0;
            sync1 <= 1'b0;
        end else begin
            sync0 <= btn_raw;
            sync1 <= sync0;
        end
    end

    reg [4:0] cnt;
    always @(posedge clk) begin
        if (rst) begin
            cnt       <= 5'd0;
            btn_level <= 1'b0;
            btn_pulse <= 1'b0;
        end else begin
            btn_pulse <= 1'b0;
            if (sync1 == btn_level) begin
                cnt <= 5'd0;
            end else if (tick_1khz) begin
                if (cnt == `DEBOUNCE_MS - 1) begin
                    cnt       <= 5'd0;
                    btn_level <= sync1;
                    if (sync1) btn_pulse <= 1'b1;
                end else begin
                    cnt <= cnt + 5'd1;
                end
            end
        end
    end
endmodule

`default_nettype wire
