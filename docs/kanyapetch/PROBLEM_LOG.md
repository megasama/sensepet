# M2 Problem log

| Problem | Cause | Mitigation / status |
|---|---|---|
| Presentation prototype has four menu cards, team spec five | Newer interface includes COLOR | Added fifth color card; port unchanged |
| Different name encoding from earlier proposal discussion | Team uses 6 × 5 bit LSB-first, not ASCII | Exact shared headers and glyph adapter |
| Pixel shifts when synchronous ROM is used | ROM read latency | Three-stage pipeline with aligned sync, testbench prepared; pending HDL sim |
| Original frame dump timeout when skipping many frames | Fixed 3-frame watchdog | Bounded frames 0..120, larger timeout, pixel-coordinate/sync checks and +blink |
| Preview must work without teammates or board | M1/M5 not implemented in M2 scope | Standalone keyboard mock + port inspector, distinct actual RTL snapshot route |
| Icarus not present in creation environment | Dependency retrieval unavailable | Windows runner and testbenches included; report NOT RUN honestly |
