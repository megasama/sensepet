# =============================================================================
# create_project.tcl  —  สร้างโปรเจกต์ Vivado จากไฟล์ใน repo  (โค้ดกลาง)
# -----------------------------------------------------------------------------
# วิธีใช้ (เลือกอย่างใดอย่างหนึ่ง):
#   1) เปิด Vivado -> Tcl Console -> cd ไปที่โฟลเดอร์ repo -> source scripts/create_project.tcl
#   2) Terminal:  vivado -mode batch -source scripts/create_project.tcl
# ได้โปรเจกต์ที่ vivado/sensepet.xpr (โฟลเดอร์ vivado/ ไม่ขึ้น git)
# เพิ่มไฟล์ .v ใหม่แล้ว -> รันสคริปต์นี้ซ้ำ หรือ Add Sources เองในโปรเจกต์
# =============================================================================
set repo [file normalize [file dirname [info script]]/..]
cd $repo

create_project sensepet $repo/vivado -part xc7a100tcsg324-1 -force

# RTL
set rtl_files [concat \
    [glob -nocomplain rtl/*.v] \
    [glob -nocomplain rtl/*/*.v]]
add_files -norecurse $rtl_files
add_files -norecurse [glob rtl/include/*.vh]
set_property file_type {Verilog Header} [get_files *.vh]
set mem_files [glob -nocomplain rtl/*/mem/*.mem]
if {[llength $mem_files] > 0} { add_files -norecurse $mem_files }
set_property include_dirs [list $repo/rtl/include] [get_filesets sources_1]

# Constraints
add_files -fileset constrs_1 -norecurse constraints/sensepet.xdc

# Simulation
set sim_files [glob -nocomplain sim/*/*.v]
if {[llength $sim_files] > 0} { add_files -fileset sim_1 -norecurse $sim_files }
set_property include_dirs [list $repo/rtl/include] [get_filesets sim_1]

set_property top sensepet_top [get_filesets sources_1]
set_property top tb_top_smoke [get_filesets sim_1]
update_compile_order -fileset sources_1

puts "SensePet project created at $repo/vivado/sensepet.xpr"
