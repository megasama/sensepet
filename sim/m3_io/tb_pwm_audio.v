// =============================================================================
// tb_pwm_audio.v  —  testbench ของ pwm_audio  (เจ้าของ: Rinrada M3)
// รัน:  ./sim/run.sh sim/m3_io/tb_pwm_audio.v
// ลด clock เหลือ 1 MHz ใน sim: 1 ms = 1000 cycle (เร็วกว่าของจริง 100 เท่า)
// วัดความถี่จากจำนวนครั้งที่ขา aud_pwm_o เปลี่ยนค่า ใน 1 ช่วงเวลา
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_pwm_audio;
    localparam integer CLK_HZ = 1_000_000;

    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == CLK_HZ / 1000 - 1) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == CLK_HZ / 1000 - 1);
    end

    reg              sfx_start    = 1'b0;
    reg [`SFX_W-1:0] sfx_id       = `SFX_CLICK;
    reg              heartbeat_en = 1'b0;
    reg              warn_en      = 1'b0;
    wire             aud_pwm_o, aud_sd;

    pwm_audio #(.CLK_HZ(CLK_HZ)) dut (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .sfx_start(sfx_start), .sfx_id(sfx_id),
        .heartbeat_en(heartbeat_en), .warn_en(warn_en),
        .aud_pwm_o(aud_pwm_o), .aud_sd(aud_sd)
    );

    // ---- นับจำนวนครั้งที่ output เปลี่ยน (1 คาบ = เปลี่ยน 2 ครั้ง)
    integer toggles = 0;
    reg     last = 1'b0;
    always @(posedge clk) begin
        if (aud_pwm_o != last) toggles = toggles + 1;
        last <= aud_pwm_o;
    end

    task wait_ms(input integer n);
        begin
            repeat (n * (CLK_HZ / 1000)) @(posedge clk);
        end
    endtask

    // วัดความถี่ (Hz) ในช่วง ms มิลลิวินาที
    integer freq;
    task measure(input integer ms);
        begin
            toggles = 0;
            wait_ms(ms);
            freq = (toggles * 1000) / (2 * ms);
        end
    endtask

    task play(input [`SFX_W-1:0] id);
        begin
            @(negedge clk); sfx_id = id; sfx_start = 1'b1;
            @(negedge clk); sfx_start = 1'b0;
        end
    endtask

    integer errors = 0;
    task check_freq(input integer want, input [8*48-1:0] msg);
        begin
            if (freq < want - want / 20 - 2 || freq > want + want / 20 + 2) begin
                errors = errors + 1;
                $display("FAIL: %0s  (got %0d Hz, want ~%0d Hz)", msg, freq, want);
            end else
                $display("ok:   %0s  (%0d Hz)", msg, freq);
        end
    endtask

    initial begin
        $dumpfile("tb_pwm_audio.vcd");
        $dumpvars(0, tb_pwm_audio);

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // ---- เคส 1: ไม่มีอะไรเปิด -> เงียบ
        measure(50);
        check_freq(0, "case1: idle is silent");
        if (aud_sd !== 1'b1) begin errors = errors + 1; $display("FAIL: aud_sd must be 1"); end

        // ---- เคส 2: SFX_WRONG = 220 Hz ยาว 300 ms
        play(`SFX_WRONG);
        wait_ms(20);
        measure(200);
        check_freq(220, "case2: SFX_WRONG plays 220 Hz");

        // ---- เคส 3: หลังเสียงจบ ต้องเงียบ
        wait_ms(150);
        measure(50);
        check_freq(0, "case3: silent after SFX ends");

        // ---- เคส 4: SFX_EAT โน้ตแรก 523 Hz แล้วไปโน้ตที่สอง 659 Hz
        play(`SFX_EAT);
        wait_ms(10);
        measure(60);
        check_freq(523, "case4a: SFX_EAT note 1 (523 Hz)");
        wait_ms(20);
        measure(60);
        check_freq(659, "case4b: SFX_EAT note 2 (659 Hz)");
        wait_ms(300);

        // ---- เคส 5: warn_en -> บี๊บ 1000 Hz 100 ms แล้วเงียบ 900 ms
        warn_en = 1'b1;
        wait_ms(10);
        measure(80);
        check_freq(1000, "case5a: warn beep 1000 Hz");
        wait_ms(50);
        measure(500);
        check_freq(0, "case5b: warn is quiet between beeps");

        // ---- เคส 6: heartbeat ชนะ warn -> 110 Hz
        heartbeat_en = 1'b1;
        wait_ms(10);
        measure(60);
        check_freq(110, "case6: heartbeat (110 Hz) beats warn");

        // ---- เคส 7: เสียงสั้นตัดเข้ามาระหว่าง heartbeat -> CLICK 1500 Hz
        wait_ms(900);
        play(`SFX_CLICK);
        wait_ms(5);
        measure(20);
        check_freq(1500, "case7: SFX_CLICK interrupts heartbeat");

        // ---- เคส 8: ปิดทุกอย่าง -> เงียบ
        heartbeat_en = 1'b0; warn_en = 1'b0;
        wait_ms(50);
        measure(100);
        check_freq(0, "case8: all off is silent");

        if (errors == 0) $display("PASS: tb_pwm_audio");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

`default_nettype wire
