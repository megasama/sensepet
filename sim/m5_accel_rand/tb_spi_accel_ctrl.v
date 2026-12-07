// =============================================================================
// tb_spi_accel_ctrl.v  —  เจ้าของ: Warattaya (M5)
// ทดสอบ spi_accel_ctrl กับ "ชิป ADXL362 ปลอม" (adxl362_model อยู่ท้ายไฟล์นี้)
//   ชุด A (ชิปปกติ DEVID = 0xAD, X = 100, Y = -50, Z = 1000):
//     - init ถูกลำดับ: 0x1F<-0x52, อ่าน DEVID, 0x2C<-0x13, 0x2D<-0x02
//     - accel_ok = 1 และค่า X/Y/Z ออกตรง (รวมค่าติดลบ)
//     - accel_valid มาเป็น pulse ทุก 10 ms
//     - SCLK ≈ 1 MHz (ครึ่งคาบ 50 cycle), MOSI เปลี่ยนเฉพาะตอน SCLK = 0,
//       SCLK ว่างเป็น 0 ตอน CSN = 1
//   ชุด B (ชิปเสีย DEVID = 0x00):
//     - accel_ok = 0 ตลอด, ไม่มี accel_valid, และลองอ่าน DEVID ใหม่ (retry)
//   ชุด C (accel_sensor ทั้งก้อน ต่อกับชิปปกติ): เช็คว่าต่อสายข้างในถูก
// tick_1khz ใน tb ยิงทุก 1000 cycle (เร็วกว่าจริง 100 เท่า) ให้ sim จบไว
// รัน: ./sim/run.sh sim/m5_accel_rand/tb_spi_accel_ctrl.v
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"

module tb_spi_accel_ctrl;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    // ---- tick ปลอม: ทุก 1000 cycle
    reg tick_1khz = 1'b0;
    integer tcnt = 0;
    always @(posedge clk) begin
        tcnt      <= (tcnt == 999) ? 0 : tcnt + 1;
        tick_1khz <= (tcnt == 999);
    end

    // ================================================================ ชุด A
    wire a_sclk, a_mosi, a_csn, a_miso;
    wire signed [`ACC_W-1:0] a_x, a_y, a_z;
    wire a_valid, a_ok;
    spi_accel_ctrl dut_a (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .sclk(a_sclk), .mosi(a_mosi), .csn(a_csn), .miso(a_miso),
        .accel_x(a_x), .accel_y(a_y), .accel_z(a_z),
        .accel_valid(a_valid), .accel_ok(a_ok)
    );
    adxl362_model #(.DEVID(8'hAD), .X(100), .Y(-50), .Z(1000)) chip_a (
        .sclk(a_sclk), .mosi(a_mosi), .csn(a_csn), .miso(a_miso)
    );

    // ================================================================ ชุด B
    wire b_sclk, b_mosi, b_csn, b_miso;
    wire signed [`ACC_W-1:0] b_x, b_y, b_z;
    wire b_valid, b_ok;
    spi_accel_ctrl dut_b (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .sclk(b_sclk), .mosi(b_mosi), .csn(b_csn), .miso(b_miso),
        .accel_x(b_x), .accel_y(b_y), .accel_z(b_z),
        .accel_valid(b_valid), .accel_ok(b_ok)
    );
    adxl362_model #(.DEVID(8'h00), .X(0), .Y(0), .Z(0)) chip_b (
        .sclk(b_sclk), .mosi(b_mosi), .csn(b_csn), .miso(b_miso)
    );

    // ================================================================ ชุด C
    wire c_sclk, c_mosi, c_csn, c_miso;
    wire signed [`ACC_W-1:0] c_x, c_y, c_z, c_mag;
    wire c_valid, c_ok, c_event;
    wire [`SHAKE_W-1:0] c_level;
    wire [6:0] c_amt;
    accel_sensor dut_c (
        .clk(clk), .rst(rst), .tick_1khz(tick_1khz),
        .acl_sclk(c_sclk), .acl_mosi(c_mosi), .acl_csn(c_csn), .acl_miso(c_miso),
        .accel_x(c_x), .accel_y(c_y), .accel_z(c_z),
        .accel_valid(c_valid), .accel_ok(c_ok),
        .shake_mag(c_mag), .shake_event(c_event), .shake_level(c_level), .shake_amt(c_amt)
    );
    adxl362_model #(.DEVID(8'hAD), .X(-200), .Y(7), .Z(-1000)) chip_c (
        .sclk(c_sclk), .mosi(c_mosi), .csn(c_csn), .miso(c_miso)
    );

    // ================================================================ ตัวตรวจ
    integer errors = 0;
    task fail(input [8*240-1:0] msg);
        begin
            errors = errors + 1;
            if (errors <= 20) $display("FAIL: %0s  (t=%0t)", msg, $time);
        end
    endtask

    // ---- MOSI ต้องเปลี่ยนตอน SCLK = 0 เท่านั้น (mode 0)
    always @(a_mosi) if (!rst && a_sclk === 1'b1 && a_csn === 1'b0)
        fail("MOSI changed while SCLK = 1");

    // ---- SCLK ต้องเป็น 0 ตอน CSN = 1
    always @(posedge a_sclk) if (a_csn !== 1'b0) fail("SCLK rose while CSN = 1");

    // ---- วัดครึ่งคาบ SCLK (นับ cycle ระหว่างขอบ ตอน CSN = 0)
    //      (ไม่นับช่วงแรกจาก CSN ลงถึงขาขึ้นแรก เพราะนั่นคือ setup time ไม่ใช่คาบ SCLK)
    integer edge_gap = 0, min_gap = 1000000, max_gap = 0;
    reg     prev_sclk = 1'b0, seen_edge = 1'b0;
    always @(posedge clk) begin
        if (a_csn == 1'b0) begin
            edge_gap <= edge_gap + 1;
            if (a_sclk != prev_sclk) begin
                if (seen_edge) begin
                    if (edge_gap + 1 < min_gap) min_gap = edge_gap + 1;
                    if (edge_gap + 1 > max_gap) max_gap = edge_gap + 1;
                end
                seen_edge <= 1'b1;
                edge_gap  <= 0;
            end
        end else begin
            edge_gap  <= 0;
            seen_edge <= 1'b0;
        end
        prev_sclk <= a_sclk;
    end

    // ---- นับ accel_valid และวัดระยะห่าง
    integer a_valid_cnt = 0, b_valid_cnt = 0, c_valid_cnt = 0;
    integer last_valid_t = -1, valid_gap_err = 0;
    integer cyc = 0;
    always @(posedge clk) begin
        cyc <= cyc + 1;
        if (a_valid) begin
            a_valid_cnt <= a_valid_cnt + 1;
            if (last_valid_t >= 0 && (cyc - last_valid_t) != 10000) valid_gap_err <= valid_gap_err + 1;
            last_valid_t <= cyc;
            if (a_x !== 12'sd100)   fail("A: accel_x != 100");
            if (a_y !== -12'sd50)   fail("A: accel_y != -50");
            if (a_z !== 12'sd1000)  fail("A: accel_z != 1000");
        end
        if (b_valid) b_valid_cnt <= b_valid_cnt + 1;
        if (b_ok)    fail("B: accel_ok = 1 with wrong DEVID");
        if (c_valid) begin
            c_valid_cnt <= c_valid_cnt + 1;
            if (c_x !== -12'sd200 || c_y !== 12'sd7 || c_z !== -12'sd1000)
                fail("C: XYZ through accel_sensor mismatch");
        end
    end

    initial begin
        $dumpfile("tb_spi_accel_ctrl.vcd");
        $dumpvars(0, tb_spi_accel_ctrl);

        repeat (10) @(posedge clk);
        rst = 1'b0;

        // รอ ~ 250 ms ของเวลาจำลอง (250 tick)
        repeat (250_000) @(posedge clk);

        // ---- ชุด A
        if (!a_ok) fail("A: accel_ok never set");
        if (chip_a.wr_sreset != 1) fail("A: soft reset 0x1F<-0x52 not written exactly once");
        if (chip_a.wr_filter != 1) fail("A: filter 0x2C<-0x13 not written once");
        if (chip_a.wr_power  != 1) fail("A: power 0x2D<-0x02 not written once");
        if (chip_a.order_ok  != 1) fail("A: init order wrong (reset -> DEVID -> filter -> power)");
        if (a_valid_cnt < 20) fail("A: too few accel_valid (expect every 10 ms)");
        if (valid_gap_err != 0) fail("A: accel_valid spacing is not 10 ms");
        if (min_gap != 50 || max_gap != 50) fail("A: SCLK half period is not 50 cycles (1 MHz)");

        // ---- ชุด B
        if (b_valid_cnt != 0) fail("B: accel_valid with broken chip");
        if (chip_b.rd_devid < 2) fail("B: no DEVID retry");

        // ---- ชุด C
        if (!c_ok) fail("C: accel_ok not set via accel_sensor");
        if (c_valid_cnt < 20) fail("C: accel_valid missing via accel_sensor");
        if (c_event) fail("C: shake_event while still (not shaken)");

        $display("  A: valid %0d ครั้ง, SCLK ครึ่งคาบ %0d..%0d cycle ; B: อ่าน DEVID %0d ครั้ง ; C: valid %0d ครั้ง",
                 a_valid_cnt, min_gap, max_gap, chip_b.rd_devid, c_valid_cnt);
        if (errors == 0) $display("PASS: tb_spi_accel_ctrl");
        else             $display("DONE with %0d error(s)", errors);
        $finish;
    end
endmodule

// =============================================================================
// adxl362_model — ชิป ADXL362 ปลอม (ใช้ใน sim เท่านั้น)
//   - รับคำสั่ง 0x0A (เขียน) / 0x0B (อ่าน) + address แล้วเขียน/อ่านต่อเนื่อง (address +1 อัตโนมัติ)
//   - SPI mode 0: อ่าน MOSI ตอน SCLK ขาขึ้น, เปลี่ยน MISO ตอนขาลง
//   - นับว่า master เขียน register สำคัญกี่ครั้ง และเรียงลำดับถูกไหม
// =============================================================================
module adxl362_model #(
    parameter [7:0]   DEVID = 8'hAD,
    parameter integer X = 0,
    parameter integer Y = 0,
    parameter integer Z = 0
) (
    input  wire sclk,
    input  wire mosi,
    input  wire csn,
    output reg  miso
);
    reg [7:0] regs [0:63];
    reg [7:0] sh_in, sh_out, cmd, addr;
    integer   bitcnt, bytecnt;
    integer   wr_sreset = 0, wr_filter = 0, wr_power = 0, rd_devid = 0;
    integer   step = 0;          // 0:รอ reset 1:รอ DEVID 2:รอ filter 3:รอ power 4:ครบ
    reg       order_ok = 1'b0;

    // แปลงเป็น 12 บิต แล้วแยก L/H (H มีบิต sign ขยายถึงบิต 7 แบบชิปจริง)
    localparam [11:0] x12 = X, y12 = Y, z12 = Z;
    integer i;
    initial begin
        for (i = 0; i < 64; i = i + 1) regs[i] = 8'h00;
        regs[8'h00] = DEVID;
        regs[8'h0E] = x12[7:0];  regs[8'h0F] = {{4{x12[11]}}, x12[11:8]};
        regs[8'h10] = y12[7:0];  regs[8'h11] = {{4{y12[11]}}, y12[11:8]};
        regs[8'h12] = z12[7:0];  regs[8'h13] = {{4{z12[11]}}, z12[11:8]};
        miso = 1'b0;
    end

    // เริ่ม transaction ใหม่ทุกครั้งที่ CSN ลง
    always @(negedge csn) begin
        bitcnt  = 0;
        bytecnt = 0;
    end

    // ขาขึ้น: รับบิตจาก master
    always @(posedge sclk) if (!csn) begin
        sh_in  = {sh_in[6:0], mosi};
        bitcnt = bitcnt + 1;
        if (bitcnt == 8) begin
            bitcnt = 0;
            case (bytecnt)
                0: cmd  = sh_in;
                1: begin
                    addr = sh_in;
                    if (cmd == 8'h0B && addr == 8'h00) begin
                        rd_devid = rd_devid + 1;
                        if (step == 1) step = 2;
                    end
                end
                default: if (cmd == 8'h0A) begin
                    if (addr == 8'h1F && sh_in == 8'h52) begin wr_sreset = wr_sreset + 1; if (step == 0) step = 1; end
                    if (addr == 8'h2C && sh_in == 8'h13) begin wr_filter = wr_filter + 1; if (step == 2) step = 3; end
                    if (addr == 8'h2D && sh_in == 8'h02) begin
                        wr_power = wr_power + 1;
                        if (step == 3) begin step = 4; order_ok = 1'b1; end
                    end
                    if (addr != 8'h1F) regs[addr[5:0]] = sh_in;   // เก็บค่าที่เขียน (ยกเว้น reset)
                    addr = addr + 1;
                end
            endcase
            bytecnt = bytecnt + 1;
        end
    end

    // ขาลง: ส่งบิตถัดไปให้ master (เฉพาะตอนอ่าน หลังได้ cmd + addr แล้ว)
    always @(negedge sclk) if (!csn && cmd == 8'h0B && bytecnt >= 2) begin
        if (bitcnt == 0) begin
            sh_out = regs[addr[5:0]];
            addr   = addr + 1;
        end
        miso   = sh_out[7];
        sh_out = {sh_out[6:0], 1'b0};
    end
endmodule

`default_nettype wire
