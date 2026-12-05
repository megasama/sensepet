# M2 interface contract and rendering architecture

Source: team starter archive (M2 guide pp. 1–4, Interface Spec pp. 3–8, `sensepet_defs.vh`, original `video_top.v`); visual reference: SensePet Proposal Presentation pp. 10–12. Source files reproduced under reference/ and rtl/include/. The generated UI keeps pet color selection in SETUP and uses four care actions during gameplay, while preserving the pastel style, rabbit, status header and ICU switch panel; the graphics are an FPGA-constrained pixel-art reinterpretation, not an exact reproduction of the web mockup.

## Physical contract — 29 inputs, 5 outputs (exact declaration preserved)

All signals below are active-high levels, except `pix_ce` is a one-clock pulse and VGA sync outputs are active-low. M2 assumes all incoming game signals are already in the team 100MHz clock domain; input conditioning/CDC is outside M2. No game-reset port: M1 changes game_state; M2 keeps VGA running. A new game must not reset vga_sync.

| Port | Dir | Bits | Source / meaning |
|---|---|---:|---|
| clk | in | 1 | top 100MHz |
| rst | in | 1 | system reset, synchronous active high |
| pix_ce | in | 1 | clock_tick_gen pulse every 4 cycles |
| blink | in | 1 | clock_tick_gen 2Hz square wave |
| game_state | in | 3 | M1 0 title 1 setup 2 awake 3 sleep 4 ICU 5 dead |
| setup_phase | in | 1 | M1 0 name 1 color |
| hunger | in | 7 | M1 0..100, high means full |
| happiness | in | 7 | M1 0..100 |
| health | in | 7 | M1 0..100 |
| emotion | in | 3 | M1 0 happy 1 hungry 2 sick 3 dizzy 4 sleepy |
| menu_sel | in | 3 | M1/M2 gameplay menu: 0 feed 1 play 2 medicine 3 light; color is selected in SETUP |
| pet_color | in | 2 | M1 palette index |
| name_chars | in | 30 | M1 6*5 bits; char0 LSB |
| name_cursor | in | 3 | M1 0..5 selected position |
| anim_id | in | 3 | M1 0 idle 1 eat 2 play 3 med 4 notice 5 jump |
| dizzy_active | in | 1 | M1 dizziness overlay, independent of emotion |
| temp_level | in | 2 | M4 via top/sensor mux 0 normal 1 warm 2 hot |
| critical_active | in | 1 | M1 emergency countdown status |
| countdown_sec | in | 6 | M1 0..30 real seconds |
| age_days | in | 14 | M1 0..9999 pet days |
| icu_round | in | 2 | M1 round 0..2, render +1 |
| expr_nvars | in | 2 | M5 1..3 (0 shows preparing) |
| expr_v0 | in | 4 | M5 first switch index 0..15 |
| expr_v1 | in | 4 | M5 second switch index |
| expr_v2 | in | 4 | M5 third switch index |
| expr_op1 | in | 2 | M5 0 AND 1 OR 2 XOR |
| expr_op2 | in | 2 | M5 0 AND 1 OR 2 XOR |
| expr_target | in | 1 | M5 required Boolean result |
| sw | in | 16 | conditioned switch levels from top/M3 |
| vga_r | out | 4 | VGA red nibble |
| vga_g | out | 4 | VGA green nibble |
| vga_b | out | 4 | VGA blue nibble |
| vga_hs | out | 1 | active-low horizontal sync |
| vga_vs | out | 1 | active-low vertical sync |

`video_top` remains exactly compatible by name and width, has no `anim_done`, no buttons or raw sensor ports, and no `expr_ready` port. `expr_nvars==0` can be rendered as preparing, but if generator keeps an old nonzero expression while regenerating, VGA cannot know it is stale. M1/M5 should coordinate expression-valid state; do not invent a new port unilaterally.

## Internal modules / registers

`vga_sync(clk,rst,pix_ce)->hcount[9:0],vcount[9:0],hsync,vsync,active,frame_end`: 0..799,0..524; frame_end one enable at 799,524. 640 active, 16 front, 96 sync, 48 back. 480 active, 10 front, 2 sync, 33 back. No derived clock.

`video_top`: copies all display inputs into `f_*` registers at frame_end (and captures once at startup); stable for a complete frame. `hs_pipe/vs_pipe[2:0]` align sync with 3 stage RGB pipeline.

`renderer`: select scene using frame-latched game data; procedural rectangles, text, sprites; no framebuffer. Internal `bg/fg[11:0]`, `font_on`, `sprite_on`, `label_id[7:0]`, `label_index[4:0]`, `glyph_code[6:0]`, `gx/gy[2:0]`, `sprite_addr[14:0]`, `pose_id[4:0]`, `palette_body[11:0]`.

- `font_rom(clk,addr[9:0])->data[7:0]`: synchronous 1-clock, address `{ASCII[6:0],row[2:0]}`, bit 7 left.
- `sprite_rom(clk,addr[14:0])->data[1:0]`: synchronous 1-clock, address `{pose[4:0],y[4:0],x[4:0]}`, transparent 0, color 1, outline 2, accent 3. 32 poses allocated, 19 populated. 65,536 sprite bits + 8,192 font bits before physical packing; actual BRAM inferred utilization must be checked.
- `rgb[11:0]`: final `{R,G,B}`; outside active black. ROMs initialized from mem filenames only, as required by team.

Pipeline timing at 100MHz: at CE edge N counter advances to a new pixel; N+1 captures scene and flags; N+2 captures glyph lookup/ROM addresses; N+3 synchronous ROM output and aligned flags become valid; next CE at N+4 samples the pixel. HS/VS shift by the same three clocks. All RTL registers synchronous except original reset_sync helper. Team `pix_ce` must remain one pulse every four clocks. At 25MHz actual refresh 25e6/(800*525) = 59.5238Hz. Physical compatibility and 10ns timing still unverified.

## UI decisions / precedence

- State first: Title / Setup / Awake / Sleep / ICU / Dead. Sleep and Dead force resting/dead base pose. ICU forces patient pose. In Awake, active action ID chooses an animation pair, otherwise Hot or Sick, Warm, then supplied emotion selects pose; independent dizzy and heat effects drawn on top. This is visual precedence only, not M1's gameplay emotion priority.
- Animation alternates using frame-snapshotted `blink`, M1 owns 2s action and 3s dizzy duration. Two distinct images per action, jumping moves the sprite vertically; sleep uses Zzz; heat overlays warm warning/hot sweat; ICU heartbeat trace pulses with blink.
- Render leading zeros on numbers and switch labels for stable widths; `SW03` means SW3. Names use ASCII mapping only internally.
- Buttons match Interface Spec: left/right choose, center confirms, up/down change character or hold up to accelerate. Gameplay UI has four care menu items; pet color is selected in SETUP. Feed/Play show LOCKED while sleeping.
- Stat bars are filled in proportion to clamped stat; critical red blinking. At zero show 2px empty marker. Countdown is independent and shown during Awake and Sleep.
- 16 switches drawn SW15..SW0 like board; 1/2/3 variable expressions and operators, parentheses, target, current round; renderer doesn't evaluate correctness (M1 owns checker).

## Integration handoff

Copy only rtl/m2_video and .mem + sim/m2_video into team repo. Shared constants and team top remain unchanged. Run team's `scripts/create_project.tcl` to add ROM files; use STUB_GAME_CORE until M1 is implemented; check M5 `expr_nvars` stability. Verify no X/blanking misalignment, then check Vivado synthesis/implementation 100MHz timing, BRAM and physical monitor. M2 fixture under demo/ is not part of main integration.
