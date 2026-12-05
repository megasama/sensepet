"""Generate editable 32x32 indexed sprites and hand-authored 8x8 glyphs.
No external fonts or images. Requires Pillow only for asset regeneration.
Run from any directory: python tools/make_assets.py
"""
from pathlib import Path
from PIL import Image, ImageDraw
import json
ROOT=Path(__file__).resolve().parents[1]; MEM=ROOT/'rtl/m2_video/mem'
# 5x7 bitmap patterns, centered in an 8x8 cell. Each number is a row, bit 4 left.
FONT={
'A':[14,17,17,31,17,17,17],'B':[30,17,17,30,17,17,30],'C':[14,17,16,16,16,17,14],'D':[30,17,17,17,17,17,30],
'E':[31,16,16,30,16,16,31],'F':[31,16,16,30,16,16,16],'G':[14,17,16,23,17,17,15],'H':[17,17,17,31,17,17,17],
'I':[14,4,4,4,4,4,14],'J':[7,2,2,2,18,18,12],'K':[17,18,20,24,20,18,17],'L':[16,16,16,16,16,16,31],
'M':[17,27,21,21,17,17,17],'N':[17,25,21,19,17,17,17],'O':[14,17,17,17,17,17,14],'P':[30,17,17,30,16,16,16],
'Q':[14,17,17,17,21,18,13],'R':[30,17,17,30,20,18,17],'S':[15,16,16,14,1,1,30],'T':[31,4,4,4,4,4,4],
'U':[17,17,17,17,17,17,14],'V':[17,17,17,17,17,10,4],'W':[17,17,17,21,21,21,10],'X':[17,17,10,4,10,17,17],
'Y':[17,17,10,4,4,4,4],'Z':[31,1,2,4,8,16,31],
'0':[14,17,19,21,25,17,14],'1':[4,12,4,4,4,4,14],'2':[14,17,1,2,4,8,31],'3':[30,1,1,14,1,1,30],
'4':[2,6,10,18,31,2,2],'5':[31,16,16,30,1,1,30],'6':[14,16,16,30,17,17,14],'7':[31,1,2,4,8,8,8],
'8':[14,17,17,14,17,17,14],'9':[14,17,17,15,1,1,14],
' ':[0]*7, '/':[1,2,2,4,8,8,16], ':':[0,4,4,0,4,4,0], '=':[0,0,31,0,31,0,0],
'(':[2,4,8,8,8,4,2], ')':[8,4,2,2,2,4,8], '-':[0,0,0,31,0,0,0], '%':[25,25,2,4,8,19,19],
'+':[0,4,4,31,4,4,0], '!':[4,4,4,4,4,0,4], '.':[0,0,0,0,0,4,4], '<':[1,2,4,8,4,2,1], '>':[16,8,4,2,4,8,16],
'?':[14,17,1,2,4,0,4], '*':[0,21,14,31,14,21,0], '_':[0,0,0,0,0,0,31]}
font=[]
for n in range(128): font.extend([0]+[v<<2 for v in FONT.get(chr(n),[0]*7)])
# 0 transparent, 1 pet fill, 2 outline, 3 accent. All poses use the same palette.
poses=['happy','hungry','sick','dizzy','sleep','warm','hot','dead','eat_a','eat_b','play_a','play_b','med_a','med_b','notice_a','notice_b','jump_a','jump_b','icu']
def bunny(pose):
    im=Image.new('L',(32,32),0); d=ImageDraw.Draw(im)
    sleep=pose=='sleep'; dead=pose in ('dead','icu'); jump=pose in ('jump_b','play_b')
    off=-2 if jump else 0
    # unified silhouette, ears lean slightly; draw outer then inner geometry.
    def P(points,fill):d.polygon([(x,y+off) for x,y in points],fill=fill)
    outline=[(5,15),(4,7),(4,3),(6,2),(8,3),(11,12),(12,12),(12,5),(14,3),(16,4),(17,12),(21,13),(25,16),(28,21),(28,26),(26,29),(22,29),(21,27),(22,25),(19,25),(18,29),(15,30),(12,28),(11,25),(10,25),(9,29),(7,30),(5,28),(4,24),(4,19)]
    inner=[(7,15),(6,7),(6,4),(7,5),(10,14),(14,14),(14,6),(15,5),(15,13),(20,15),(24,17),(26,21),(26,26),(25,27),(23,27),(24,24),(18,23),(16,28),(14,28),(13,24),(9,23),(8,27),(7,28),(6,25),(6,19)]
    P(outline,2);P(inner,1)
    # inner ear highlights and blush
    P([(7,6),(8,8),(9,12),(8,12)],3); P([(15,7),(15,10),(14,10)],3)
    def line(points,fill=2):d.line([(x,y+off) for x,y in points],fill=fill,width=1)
    if dead:
        for x in (9,14):line([(x,17),(x+2,19)]);line([(x+2,17),(x,19)])
        line([(11,23),(12,22),(14,22),(15,23)])
    elif sleep:
        line([(8,18),(9,19),(10,19),(11,18)]);line([(13,18),(14,19),(15,19),(16,18)]);line([(11,23),(14,23)])
    else:
        line([(9,16),(9,19)]);line([(14,16),(14,19)])
        if pose in ('hungry','sick','warm','hot','dizzy'):
            line([(10,23),(11,22),(13,22),(14,23)])
        elif pose=='eat_b':d.ellipse((10,21+off,13,24+off),fill=2)
        else:line([(10,21),(11,22),(13,22),(14,21)])
        d.point((7,21+off),fill=3);d.point((16,21+off),fill=3)
    # compact props in unused space, two visually distinct frames per action
    if pose.startswith('eat'):
        x=1 if pose.endswith('a') else 3; d.rectangle((x,22,x+2,24),fill=3);d.point((x+1,21),fill=2)
    if pose.startswith('play'):
        x=26 if pose.endswith('a') else 28;d.ellipse((x-2,2,x+2,6),fill=2);d.point((x,4),fill=3)
    if pose.startswith('med'):
        x=23 if pose.endswith('a') else 25;d.rectangle((x,4,x+4,8),fill=3);d.line((x+2,4,x+2,8),fill=2);d.line((x,6,x+4,6),fill=2)
    if pose.startswith('notice'):
        x=22 if pose.endswith('a') else 24;d.line((x,2,x,5),fill=2);d.point((x,7),fill=2)
    if pose=='sick': d.line((20,7,24,7),fill=3);d.line((22,5,22,9),fill=3)
    if pose=='warm':d.point((18,17),fill=3);d.point((19,18),fill=3)
    if pose=='hot':d.polygon([(23,5),(21,9),(23,10),(25,9)],fill=3)
    if sleep or pose=='icu':
        # Resting/ICU body reclines; rotate only these poses.
        im=im.transpose(Image.Transpose.ROTATE_90)
    return im
sprites=[]; assets=ROOT/'docs/kanyapetch/assets';assets.mkdir(parents=True,exist_ok=True)
for pose in poses:
    im=bunny(pose); vals=list(im.getdata()); sprites.extend(vals)
    rgb=Image.new('RGBA',(32,32))
    rgb.putdata([[(0,0,0,0),(255,153,204,255),(85,51,51,255),(255,238,153,255)][v] for v in vals]);rgb.save(assets/(pose+'.png'))
sprites += [0]*(32*1024-len(sprites))
MEM.mkdir(parents=True,exist_ok=True)
(MEM/'sensepet_font.mem').write_text(''.join(f'{x:02x}\n' for x in font))
(MEM/'sensepet_sprites.mem').write_text(''.join(f'{x:x}\n' for x in sprites))
(ROOT/'preview/assets.js').write_text('/* Generated from the same ROM data as RTL. */\nconst FONT='+json.dumps(font,separators=(',',':'))+';\nconst SPRITES='+json.dumps(sprites[:len(poses)*1024],separators=(',',':'))+';\n')
print(f'{len(poses)} poses; {len(font)} font rows; {len(sprites)} sprite words')
