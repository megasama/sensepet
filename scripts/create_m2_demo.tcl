# Standalone M2 demo project (not the team's main project).
# Vivado Tcl Console: cd <zip folder>; source scripts/create_m2_demo.tcl
set repo [file normalize [file dirname [info script]]/..]
cd $repo
create_project sensepet_m2_demo $repo/vivado/m2_demo -part xc7a100tcsg324-1 -force
add_files -norecurse [concat [glob rtl/m2_video/*.v] [glob rtl/common/*.v] [glob demo/*.v]]
add_files -norecurse [glob rtl/include/*.vh]
set_property file_type {Verilog Header} [get_files *.vh]
add_files -norecurse [glob rtl/m2_video/mem/*.mem]
set_property include_dirs [list $repo/rtl/include] [get_filesets sources_1]
add_files -fileset constrs_1 -norecurse demo/m2_demo.xdc
add_files -fileset sim_1 -norecurse [glob sim/m2_video/*.v]
set_property include_dirs [list $repo/rtl/include] [get_filesets sim_1]
set_property top m2_vga_demo_top [get_filesets sources_1]
set_property top tb_vga_sync [get_filesets sim_1]
update_compile_order -fileset sources_1
puts "Created standalone M2 demo; run behavioral sim then synthesis and implementation. Do not use this fixture as the team top."
