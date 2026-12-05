// =============================================================================
// tb_seg7_driver.v  —  testbench ของ seg7_driver  (เจ้าของ: Rinrada M3)
// รัน:  ./sim/run.sh sim/m3_io/tb_seg7_driver.v
// อ่านค่าที่จอ 7-seg "โชว์" จริงทั้ง 8 หลัก แล้วเทียบกับที่ควรเป็น
// ใน sim นี้ tick_1khz ทุก 10 cycle
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_seg7_driver;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 9) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 9);
    end

    reg  [`ST_W-1:0] game_state      = `ST_TITLE;
    reg              critical_active = 1'b0;
    reg  [5:0]       countdown_sec   = 6'd0;
    reg  [13:0]      age_days        = 14'd0;
    reg              dbg_en          = 1'b0;
    reg  [15:0]      dbg_value       = 16'h0000;
    wire [6:0]       seg_n;
    wire             dp_n;
    wire [7:0]       an_n;

    seg7_driver dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .game_state(game_state), .critical_active(critical_active),
        .countdown_sec(countdown_sec), .age_days(age_days),
        .dbg_en(dbg_en), .dbg_value(dbg_value),
        .seg_n(seg_n), .dp_n(dp_n), .an_n(an_n)
    );

    // ---- แปลงรูป 7-seg กลับเป็นตัวเลข (16 = ดับ, 17 = รูปแปลก)
    function integer decode;
        input [6:0] s;   // active-high {g..a}
        begin
            case (s)
                7'b0111111: decode = 0;   7'b0000110: decode = 1;
                7'b1011011: decode = 2;   7'b1001111: decode = 3;
                7'b1100110: decode = 4;   7'b1101101: decode = 5;
                7'b1111101: decode = 6;   7'b0000111: decode = 7;
                7'b1111111: decode = 8;   7'b1101111: decode = 9;
                7'b1110111: decode = 10;  7'b1111100: decode = 11;
                7'b0111001: decode = 12;  7'b1011110: decode = 13;
                7'b1111001: decode = 14;  7'b1110001: decode = 15;
                default:    decode = 17;
            endcase
        end
    endfunction

    // ---- เก็บสิ่งที่แต่ละหลักโชว์ (สุ่มอ่านกลางช่วงของแต่ละหลัก)
    integer shown [0:7];
    integer k, lows, bad_scan;
    always @(posedge clk) begin
        if (tcnt == 5) begin
            lows = 0;
            for (k = 0; k < 8; k = k + 1) if (!an_n[k]) lows = lows + 1;
            if (lows > 1) bad_scan = 1;
            for (k = 0; k < 8; k = k + 1)
                if (!an_n[k]) shown[k] = decode(~seg_n);
        end
    end

    // ---- รอให้ค่าใหม่เข้าไปก่อน แล้วเคลียร์ แล้วรอให้สแกนครบ 2 รอบ
    //      (หลักที่ดับจะเหลือค่า 16)
    task capture;
        begin
            repeat (20) @(posedge clk);
            @(negedge clk);
            for (k = 0; k < 8; k = k + 1) shown[k] = 16;
            repeat (2 * 8 * 10 + 5) @(posedge clk);
        end
    endtask

    integer errors = 0;
    task expect_digits;   // ซ้ายไปขวา: d7 d6 d5 d4 d3 d2 d1 d0
        input integer d7, d6, d5, d4, d3, d2, d1, d0;
        input [8*48-1:0] msg;
        begin
            if (shown[7] != d7 || shown[6] != d6 || shown[5] != d5 || shown[4] != d4 ||
                shown[3] != d3 || shown[2] != d2 || shown[1] != d1 || shown[0] != d0) begin
                errors = errors + 1;
                $display("FAIL: %0s", msg);
                $display("      got  %0d %0d %0d %0d | %0d %0d %0d %0d",
                         shown[7], shown[6], shown[5], shown[4],
                         shown[3], shown[2], shown[1], shown[0]);
            end
        end
    endtask

    localparam integer X = 16;   // X = หลักนั้นดับ

    initial begin
        $dumpfile("tb_seg7_driver.vcd");
        $dumpvars(0, tb_seg7_driver);
        bad_scan = 0;

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // ---- เคส 1: หน้า TITLE, ไม่มี debug -> ดับทั้งหมด
        capture;
        expect_digits(X,X,X,X, X,X,X,X, "case1: TITLE -> all blank");

        // ---- เคส 2: เล่นอยู่ อายุ 123 วัน -> "  123" ไม่มี 0 นำหน้า
        game_state = `ST_AWAKE; age_days = 14'd123;
        capture;
        expect_digits(X,X,X,X, X,1,2,3, "case2: age 123");

        // ---- เคส 3: อายุ 0 -> โชว์ 0 ตัวเดียว
        age_days = 14'd0;
        capture;
        expect_digits(X,X,X,X, X,X,X,0, "case3: age 0 shows single 0");

        // ---- เคส 4: วิกฤต countdown 30 -> โชว์ 30 แทนอายุ
        age_days = 14'd456; critical_active = 1'b1; countdown_sec = 6'd30;
        capture;
        expect_digits(X,X,X,X, X,X,3,0, "case4: countdown 30");

        // ---- เคส 5: countdown 7 -> 1 หลัก
        countdown_sec = 6'd7;
        capture;
        expect_digits(X,X,X,X, X,X,X,7, "case5: countdown 7");

        // ---- เคส 6: debug A5C3 ทางซ้าย + อายุ 9999 ทางขวา
        critical_active = 1'b0; age_days = 14'd9999;
        dbg_en = 1'b1; dbg_value = 16'hA5C3;
        capture;
        expect_digits(10,5,12,3, 9,9,9,9, "case6: debug A5C3 + age 9999");

        // ---- เคส 7: อายุเกิน 9999 -> ค้างที่ 9999
        dbg_en = 1'b0; age_days = 14'd12000;
        capture;
        expect_digits(X,X,X,X, 9,9,9,9, "case7: age > 9999 clamps to 9999");

        if (bad_scan) begin
            errors = errors + 1;
            $display("FAIL: more than one digit was on at the same time");
        end

        if (errors == 0) $display("PASS: tb_seg7_driver");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
