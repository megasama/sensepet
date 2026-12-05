# Verification status — M2 VGA/UI deliverable

## Executed checks

| Test | Result | Scope |
|---|---|---|
| `python tests/check_contract.py` | PASS | exact video_top header equality; 29 input/5 output; ROM lengths and values; shared JS/ROM byte content; VGA arithmetic |
| `node tests/mock_game.test.js` | PASS | title/setup, name encoding, color, care, animation lock, manual/auto sleep/wake, sensor fixtures, timer, ICU correct/wrong/reset, fast mode and direct fixture |
| JS syntax `node --check` | PASS | scene.js, game.js, ui.js |
| Chromium via Playwright with self-contained HTML | PASS | actual keyboard events, Enter/setup/name/color/feed, F5 and switch toggling, no page errors |
| Canvas 6 x 5 x 4 matrix | 120 rendered | `preview_matrix/`, hashes in canvas_matrix_sha256.csv; not HDL simulation |
| Canvas action animation pairs | 5 pairs visibly different by PNG equality check | Eat, Play, Medicine, Notice, Jump |
| Visual review | reviewed | prototype pp.10–11 compared with main and ICU pixel-art output; screen examples in preview_samples/ |

The browser environment blocks navigation to local files/localhost; tests loaded the self-contained HTML directly into Chromium with Playwright `set_content`. Windows file opening itself was not executed. All screenshots are from the Canvas mirror. The JS fixture uses a separate mock game, not actual M1. `preview_matrix` includes identical images for irrelevant combinations (e.g., emotion doesn't affect title), which is expected.

## Prepared, not yet executed

| Test | Status | Required |
|---|---|---|
| Icarus compile | NOT RUN | Install iverilog/vvp; environment lacked these and package retrieval failed |
| `tb_vga_sync.v` | NOT RUN | Must PASS on simulator |
| `tb_frame_dump.v` | NOT RUN | Must PASS for sync alignment, blanking and X checks; inspect actual RGB PNG |
| RTL 120-frame matrix / Canvas comparison | NOT RUN | `tools/render_matrix.py` |
| Optional M2 board fixture | NOT RUN | Vivado + Nexys A7-100T |
| Synthesized BRAM/LUT/FF and 100MHz WNS/TNS | NOT RUN | Vivado synthesis/implementation |
| Real VGA color / no flicker or tear | NOT RUN | Monitor and board |
| M1 + M5 integration | NOT RUN | Team real RTL |

No `.bit` or fake simulation PASS is included. Renderer has 3-cycle pipeline, but long combinational layout path may need additional optimization after actual timing report. If Vivado timing fails, do not change the clock contract; optimize coordinate/priority muxes or register earlier and maintain pixel latency. 25MHz gives nominal 59.52Hz rather than exact 60Hz; monitor acceptance requires board test. `expr_ready` is absent from team M2 port, so no stale-quiz detection is possible without coordination. Mock game timing for simultaneous events is an approximation; final behavior belongs to M1.

## Next verification gate for team

1. Run sync test and first real frame capture. Record simulator version and console log here.
2. Compare actual RTL screenshots for all screens and both blink phases. Check fonts, colors, 16 switches, 1/2/3-var expressions and sleep/critical overlays.
3. Run Synthesis, check inferred ROMs and utilization; Run Implementation, require timing closure at 10ns. Test with board fixture/STUB_GAME_CORE.
4. Integrate with actual game_core and ICU generator, check Game Reset keeps VGA timing. Capture real photos/video. Only then label hardware features PASS.
