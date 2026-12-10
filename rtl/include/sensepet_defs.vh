// =============================================================================
// sensepet_defs.vh  —  SensePet shared constants (ไฟล์กลาง ห้ามแก้เอง)
// -----------------------------------------------------------------------------
// ทุกไฟล์ .v ใส่บรรทัดนี้ไว้บนหัวไฟล์ (ก่อน module):
//     `include "sensepet_defs.vh"
// ถ้าต้องการเพิ่ม/แก้ค่า ให้แจ้ง Karnsinee (M1) ก่อน แล้วค่อยแก้ใน branch ของ M1
// เอกสารอธิบายทุกค่าอยู่ใน "SensePet — Interface Spec"
// =============================================================================
`ifndef SENSEPET_DEFS_VH
`define SENSEPET_DEFS_VH

// ---------------------------------------------------------------- clock / time
`define CLK_HZ            100_000_000
`define FAST_MULT         20          // กด BTNU ค้าง: เวลาในเกมเร็วขึ้น 20 เท่า

// ---------------------------------------------------------------- buttons
// index ของ btn_level[4:0] / btn_pulse[4:0]
`define BTN_C             0
`define BTN_U             1
`define BTN_L             2
`define BTN_R             3
`define BTN_D             4
`define DEBOUNCE_MS       20

// ---------------------------------------------------------------- game state
`define ST_W              3
`define ST_TITLE          3'd0        // หน้าแรก กด BTNC เริ่ม
`define ST_SETUP          3'd1        // ตั้งชื่อ + เลือกสี
`define ST_AWAKE          3'd2
`define ST_SLEEP          3'd3
`define ST_ICU            3'd4        // มินิเกมตรรกะ
`define ST_DEAD           3'd5        // หน้าตาย / New Game

`define SETUP_NAME        1'b0
`define SETUP_COLOR       1'b1

// ---------------------------------------------------------------- stats (0..100)
`define STAT_W            7
`define STAT_MAX          7'd100
`define STAT_INIT         7'd80
// ขอบของแต่ละ band
`define TH_GOOD           7'd80       // 80..100
`define TH_NORMAL         7'd50       // 50..79
`define TH_WARNING        7'd20       // 20..49
                                      // 1..19 = Critical, 0 = Depleted
`define BAND_W            3
`define BAND_DEPLETED     3'd0
`define BAND_CRITICAL     3'd1
`define BAND_WARNING      3'd2
`define BAND_NORMAL       3'd3
`define BAND_GOOD         3'd4
`define STAT_BAND(v)      (((v) == 0) ? `BAND_DEPLETED : \
                           ((v) < `TH_WARNING) ? `BAND_CRITICAL : \
                           ((v) < `TH_NORMAL)  ? `BAND_WARNING  : \
                           ((v) < `TH_GOOD)    ? `BAND_NORMAL   : `BAND_GOOD)

// บวก/ลบ stat แบบไม่ล้น (ใช้แทน + / - ทุกครั้ง)
`define SAT_ADD(a, b)     ((((a) + (b)) > 100) ? 7'd100 : ((a) + (b)))
`define SAT_SUB(a, b)     (((a) > (b)) ? ((a) - (b)) : 7'd0)

// ---------------------------------------------------------------- emotion
`define EMO_W             3
`define EMO_HAPPY         3'd0
`define EMO_HUNGRY        3'd1
`define EMO_SICK          3'd2
`define EMO_DIZZY         3'd3
`define EMO_SLEEPY        3'd4

// ---------------------------------------------------------------- menu
`define MENU_W            3
`define MENU_FEED         3'd0
`define MENU_PLAY         3'd1
`define MENU_MED          3'd2
`define MENU_LIGHT        3'd3        // Lights Off
`define MENU_COLOR        3'd4
`define MENU_COUNT        5

// ---------------------------------------------------------------- pet color
`define COLOR_W           2
`define COLOR_PINK        2'd0
`define COLOR_MINT        2'd1
`define COLOR_LAVENDER    2'd2
`define COLOR_BUTTER      2'd3
`define RGB_PINK          12'hF9C     // {R,G,B} 4 บิตต่อสี
`define RGB_MINT          12'h9EC
`define RGB_LAVENDER      12'hCAF
`define RGB_BUTTER        12'hFE9

// ---------------------------------------------------------------- pet name
`define NAME_LEN          6
`define CHAR_W            5
`define NAME_W            30          // NAME_LEN * CHAR_W ; ตัวที่ 0 = name_chars[4:0] (ซ้ายสุด)
`define CH_SPACE          5'd0
`define CH_A              5'd1        // A=1 ... Z=26
`define CH_Z              5'd26

// ---------------------------------------------------------------- animation
`define ANIM_W            3
`define ANIM_IDLE         3'd0
`define ANIM_EAT          3'd1
`define ANIM_PLAY         3'd2
`define ANIM_MED          3'd3
`define ANIM_NOTICE       3'd4        // shake Level 1
`define ANIM_JUMP         3'd5        // shake Level 2

// ---------------------------------------------------------------- temperature
`define TEMP_W            13          // ADT7420 13-bit, signed, 1 LSB = 1/16 °C
`define TLVL_W            2
`define TEMP_NORMAL       2'd0
`define TEMP_WARM         2'd1
`define TEMP_HOT          2'd2
`define TEMP_LSB_PER_C    16
`define TEMP_WARM_DELTA   8           // +0.5 °C จาก baseline (จูนบนบอร์ด เดิม 24 = +1.5 °C)
`define TEMP_HOT_DELTA    16          // +1.0 °C จาก baseline (จูนบนบอร์ด เดิม 48 = +3.0 °C)
`define TEMP_HYST         4           // 0.25 °C ต้องเย็นลงเกินนี้ถึงจะลด level
`define TEMP_BASE_SAMPLES 8           // เฉลี่ย 8 ค่าแรกหลังเปิดเครื่อง = baseline
`define TEMP_POLL_MS      250
`define ADT7420_ADDR      7'h4B
`define I2C_HZ            100_000

// ---------------------------------------------------------------- accelerometer
`define ACC_W             12          // signed, ช่วง ±2 g, 1 LSB ≈ 1 mg
`define SHAKE_W           2
`define SHAKE_NONE        2'd0
`define SHAKE_L1          2'd1
`define SHAKE_L2          2'd2
`define SHAKE_L3          2'd3
`define SHAKE_TH1         12'd300     // หน่วย mg: |dx|+|dy|+|dz| ระหว่าง 2 sample (จูนบนบอร์ด)
`define SHAKE_TH2         12'd800
`define SHAKE_TH3         12'd1600
`define SHAKE_COOLDOWN_MS 300         // ส่ง shake_event ได้ไม่เกิน 1 ครั้งต่อ 300 ms
`define SHAKE_AMT_MIN     7'd5        // Level 2 บวก Happiness 5..20 ตามแรง
`define SHAKE_AMT_MAX     7'd20
`define SPI_HZ            1_000_000
`define ADXL_CMD_WRITE    8'h0A
`define ADXL_CMD_READ     8'h0B
`define ADXL_REG_DEVID    8'h00       // ต้องอ่านได้ 8'hAD
`define ADXL_DEVID_VAL    8'hAD
`define ADXL_REG_XDATA_L  8'h0E       // 0x0E..0x13 = X_L X_H Y_L Y_H Z_L Z_H
`define ADXL_REG_SOFT_RST 8'h1F       // เขียน 8'h52
`define ADXL_REG_FILTER   8'h2C       // เขียน 8'h13 = ±2 g, 100 Hz
`define ADXL_REG_POWER    8'h2D       // เขียน 8'h02 = measurement mode

// ---------------------------------------------------------------- ICU expression
`define VAR_W             4           // เลขสวิตช์ 0..15
`define OP_W              2
`define OP_AND            2'd0
`define OP_OR             2'd1
`define OP_XOR            2'd2
// การคิดค่า: n=1 -> v0 ; n=2 -> (v0 op1 v1) ; n=3 -> ((v0 op1 v1) op2 v2)
`define ICU_ROUNDS        3
`define ICU_REVIVE        7'd50

// ---------------------------------------------------------------- sound effects
`define SFX_W             4
`define SFX_CLICK         4'd0        // เลื่อนเมนู / ยืนยัน
`define SFX_EAT           4'd1
`define SFX_PLAY          4'd2
`define SFX_MED           4'd3
`define SFX_HAPPY         4'd4        // อารมณ์เปลี่ยนเป็น Happy
`define SFX_HUNGRY        4'd5        // เสียงร้องหิว (ดังเป็นระยะ)
`define SFX_SICK          4'd6
`define SFX_DIZZY         4'd7
`define SFX_SLEEP         4'd8
`define SFX_CORRECT       4'd9        // ICU ตอบถูก
`define SFX_WRONG         4'd10       // ICU ตอบผิด
`define SFX_SURVIVE       4'd11
`define SFX_DIE           4'd12

// ---------------------------------------------------------------- game rules
// หน่วย "tick" = game_tick (1 ครั้ง/วินาที, กด BTNU = 20 ครั้ง/วินาที)
`define HUNGER_DECAY_TICKS   6        // Hunger -1 ทุก 6 tick
`define HAPPY_DECAY_TICKS    8        // Happiness -1 ทุก 8 tick
`define HEALTH_DECAY_TICKS   4        // Health -1 ทุก 4 tick ถ้า Hunger<20 หรือ Happiness<20
`define HOT_HAPPY_TICKS      5        // ร้อน: Happiness -1 ทุก 5 tick
`define HOT_HEALTH_TICKS     10       // ร้อน: Health -1 ทุก 10 tick
`define SLEEP_HUNGER_TICKS   12       // หลับ: Hunger ลดช้าลงครึ่งหนึ่ง
`define SLEEP_HEAL_TICKS     10       // หลับ: Health +1 ทุก 10 tick
`define FEED_AMT             7'd20
`define PLAY_AMT             7'd15
`define MED_AMT              7'd25
`define SLEEPY_TH            7'd25    // Happiness <= 25 -> หลับเอง
`define WAKE_TH              7'd80    // หลับเพราะง่วง ตื่นเมื่อ Happiness >= 80
`define L3_HAPPY_LOSS        7'd10
`define L3_HEALTH_LOSS       7'd5
`define DIZZY_TENTHS         30       // มึน 3.0 วินาที (นับ tick_10hz)
`define ANIM_TENTHS          20       // animation ของ action 2.0 วินาที
`define COUNTDOWN_SEC        30       // นับถอยหลังวินาทีจริง (tick_1hz)
`define AGE_TICKS_PER_DAY    60       // 1 วันของ pet = 60 game_tick
`define HUNGRY_BEEP_SEC      10

// ---------------------------------------------------------------- debug (SW[2:0] นอก ICU)
`define DBG_OFF           3'd0
`define DBG_TEMP_RAW      3'd1
`define DBG_TEMP_BASE     3'd2
`define DBG_SHAKE_MAG     3'd3
`define DBG_ACCEL_X       3'd4
`define DBG_HUNGER_HAPPY  3'd5
`define DBG_HEALTH_STATE  3'd6
`define DBG_STATUS        3'd7

`endif
