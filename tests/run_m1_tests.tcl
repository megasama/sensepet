# Usage (Vivado Tcl Console):  source C:/sensepet/tests/run_m1_tests.tcl
# Expected: 4 x PASS then "===== DONE =====". Slowest test is tb_game_core (several minutes).
set root C:/sensepet
file mkdir $root/sim_out
cd $root/sim_out
proc run_tb {top files} {
    puts "===== $top ====="
    if {[catch {exec xvlog -sv -i ../rtl/include {*}$files} r]} { puts $r; return }
    if {[catch {exec xelab $top -s ${top}_snap -timescale 1ns/1ps -debug off} r]} { puts $r; return }
    catch {exec xsim ${top}_snap -runall} r
    set fails 0
    set passed 0
    foreach l [split $r "\n"] {
        if {[regexp {^PASS} $l]} { puts $l; set passed 1 }
        if {[regexp {^INFO: [0-9]} $l]} { puts $l }
        if {[regexp {FAIL} $l]} { incr fails; if {$fails <= 10} { puts $l } }
    }
    if {$fails > 10} { puts "... and [expr {$fails-10}] more FAIL lines" }
    if {!$passed && $fails == 0} { puts "WARNING: no PASS/FAIL line found - check the log below"; puts $r }
}
run_tb tb_emotion_logic {../rtl/m1_game/emotion_logic.v ../sim/m1_game/tb_emotion_logic.v}
run_tb tb_stat_engine   {../rtl/m1_game/stat_engine.v ../sim/m1_game/tb_stat_engine.v}
run_tb tb_icu_logic     {../rtl/m1_game/icu_logic.v ../sim/m1_game/tb_icu_logic.v}
run_tb tb_game_core [concat \
    ../rtl/m1_game/game_core.v ../rtl/m1_game/game_fsm.v ../rtl/m1_game/stat_engine.v \
    ../rtl/m1_game/icu_logic.v ../rtl/m1_game/emotion_logic.v ../rtl/m1_game/sfx_ctrl.v \
    ../rtl/common/clock_tick_gen.v ../rtl/stubs/icu_expr_gen_stub.v ../sim/m1_game/tb_game_core.v]
puts "===== DONE ====="
