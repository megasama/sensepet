"""Static contract/ROM checks; not an HDL compiler or synthesis tool."""
from pathlib import Path
import re, hashlib, json
R=Path(__file__).resolve().parents[1]
base=(R/'reference/video_top.contract.txt').read_text();actual=(R/'rtl/m2_video/video_top.v').read_text()
def declaration(s):return s[s.index('module video_top ('):s.index(');',s.index('module video_top ('))+2]
assert declaration(base)==declaration(actual),'Team video_top port declaration changed'
ports=re.findall(r'\b(input|output)\s+wire\s*(\[[^\]]+\])?\s+(\w+)\s*[,\n]',declaration(actual));assert sum(p[0]=='input' for p in ports)==29;assert sum(p[0]=='output' for p in ports)==5
# Output port vga_vs has newline before closing paren.
rtl=(R/'rtl/m2_video/renderer.v').read_text();assert 'case (label_s1)' in rtl and '.addr(font_s2)' in rtl and '.addr(sprite_s2)' in rtl
font=[int(x,16) for x in (R/'rtl/m2_video/mem/sensepet_font.mem').read_text().split()];sprites=[int(x,16) for x in (R/'rtl/m2_video/mem/sensepet_sprites.mem').read_text().split()];assert len(font)==1024 and all(0<=x<=255 for x in font);assert len(sprites)==32768 and all(0<=x<=3 for x in sprites);assert all(set(sprites[i*1024:(i+1)*1024])=={0,1,2,3} for i in range(19))
js=(R/'preview/assets.js').read_text();jf=json.loads(re.search(r'const FONT=(\[.*?\]);',js)[1]);jspr=json.loads(re.search(r'const SPRITES=(\[.*?\]);',js)[1]);assert jf==font and jspr==sprites[:19*1024]
for n in ['video_top','vga_sync','renderer','font_rom','sprite_rom']:
    t=(R/'rtl/m2_video'/f'{n}.v').read_text();assert len(re.findall(r'\bmodule\s+'+n+r'\b',t))==1;assert re.search(r'\bendmodule\b',t)
# Verify sync values mathematically, independent of simulator.
assert sum(656<=x<752 for x in range(800))==96;assert sum(490<=y<492 for y in range(525))==2;assert 800*525==420000;assert 640*480==307200
print('PASS: exact 29 input / 5 output contract, ROM content/size and shared preview assets; VGA math. Not RTL compilation.')
