#!/usr/bin/env bash
# =============================================================================
# run.sh  —  รัน testbench ด้วย Icarus Verilog  (โค้ดกลาง)
# วิธีใช้ (รันจากโฟลเดอร์บนสุดของ repo):
#   ./sim/run.sh sim/common/tb_clock_tick_gen.v
#   ./sim/run.sh sim/m2_video/tb_frame_dump.v +state=4
#   STUB="STUB_GAME_CORE" ./sim/run.sh sim/common/tb_top_smoke.v   (เปิด stub ใน sim)
# ชื่อไฟล์ tb ต้องตรงกับชื่อ module ข้างใน
# ผลลัพธ์ (.vcd, frame.ppm) อยู่ในโฟลเดอร์ build/
# ใช้ Vivado แทนก็ได้: Add Sources -> Simulation Sources แล้ว Run Behavioral Simulation
# =============================================================================
set -e
cd "$(dirname "$0")/.."

TB_FILE="$1"; shift || true
if [ -z "$TB_FILE" ]; then
  echo "usage: ./sim/run.sh sim/<folder>/tb_<name>.v [+plusargs]"; exit 1
fi
TB_TOP="$(basename "$TB_FILE" .v)"
mkdir -p build

DEFS=""
for d in $STUB; do DEFS="$DEFS -D$d"; done

iverilog -g2012 -Wall -Wno-timescale -I rtl/include $DEFS -s "$TB_TOP" \
  -o "build/$TB_TOP.vvp" $(find rtl -name '*.v' | sort) "$TB_FILE"
# ไฟล์ .mem ของ sprite/font ถูก copy มาไว้ใน build/ แล้วรัน sim จากใน build/
# ดังนั้นใน Verilog ให้เขียน $readmemh("ชื่อไฟล์.mem", ...) แค่ชื่อไฟล์ ไม่ต้องมี path
# (Vivado ก็หาไฟล์ .mem จากชื่ออย่างเดียวได้ ถ้า add ไฟล์เข้าโปรเจกต์แล้ว)
find rtl -name '*.mem' -exec cp {} build/ \;
cd build
vvp -n "$TB_TOP.vvp" "$@"
