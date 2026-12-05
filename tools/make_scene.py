"""Single editable layout source. Emits synthesizable Verilog and browser canvas mirror.
No dependencies. Edit scene() below, run python tools/make_scene.py.
The browser is a mock, not a Verilog simulator. The same coordinates, palette, ROM and
pose logic are generated for both targets.
"""
from pathlib import Path
from contextlib import contextmanager
import re,json
ROOT=Path(__file__).resolve().parents[1]
V=[]; J=[]; labels={}; level=1
# RGB444 colors; all drawing is integer coordinates, half-open rectangles.
C={'cream':'FFE','paper':'FFF','pinkbg':'FEE','pink':'F9C','rose':'D68','rose2':'A46','ink':'533','muted':'875','line':'EDD','shadow':'EBC','mint':'9EC','blue':'ADF','lav':'CAF','butter':'FE9','green':'5B8','yellow':'DC5','orange':'E95','red':'D34','dark':'334','night':'223','nightcard':'445','nightline':'667','white':'FFF','gray':'AAA','light':'DDD','switch':'545','switch2':'766','violet':'A7C'}
def col(c): return C.get(c,c)
def vv(x):return str(x)
def jj(x):
    s=str(x)
    # only portable expression syntax is used in scene; no Verilog literals.
    return s

def emit(v,j): V.append('    '*level+v);J.append('    '*level+j)
@contextmanager
def when(s):
    global level
    emit(f'if ({s}) begin',f'if ({s}) {{');level+=1
    yield
    level-=1;emit('end','}')
@contextmanager
def otherwise():
    global level
    emit('else begin','else {');level+=1;yield;level-=1;emit('end','}')
def rect(x,y,w,h,c):
    a=', '.join(map(str,(x,y,w,h)));emit(f"draw_rect({a}, 12'h{col(c)});",f"rect({a}, '{col(c)}');")
def rcolor(x,y,w,h,c):
    a=', '.join(map(str,(x,y,w,h)));emit(f'draw_rect({a}, {c});',f'rect({a}, {c});')
def text(x,y,t,c='ink',scale=2):
    if len(t)>32:
        for i in range(0,len(t),32):text(x+i*8*scale,y,t[i:i+32],c,scale)
        return
    if t not in labels:labels[t]=len(labels)+1
    emit(f"draw_label({x}, {y}, {scale}, {len(t)}, 8'd{labels[t]}, 12'h{col(c)});",f"text({x}, {y}, {scale}, {json.dumps(t)}, '{col(c)}');")
def text_tall(x,y,t,c='ink'):
    """Render a compact label with normal width and doubled pixel height."""
    if t not in labels:labels[t]=len(labels)+1
    emit(f"draw_label_tall({x}, {y}, {len(t)}, 8'd{labels[t]}, 12'h{col(c)});",f"textTall({x}, {y}, {json.dumps(t)}, '{col(c)}');")
def char(x,y,ch,c='ink',scale=2):
    emit(f"draw_char({x}, {y}, {scale}, {ch}, 12'h{col(c)});",f"glyph({x}, {y}, {scale}, {ch}, '{col(c)}');")
def num(x,y,value,n=2,c='ink',scale=2):
    for i in range(n):char(x+i*8*scale,y,f'digit({value}, {10**(n-i-1)})',c,scale)
def card(x,y,w,h,fill='paper',border='line',shadow=True):
    # stepped pixel-art rounded corners, 2-pixel outline and slight lower shadow
    if shadow:
        rect(x+4,y+h-2,w-8,6,'shadow' if fill!='nightcard' else 'night')
    rect(x+4,y,w-8,h,border);rect(x,y+4,w,h-8,border)
    rect(x+4,y+2,w-8,h-4,fill);rect(x+2,y+4,w-4,h-8,fill)
def pet(x,y,pose='pose_id'):
    emit(f'draw_pet({x}, {y}, {pose});',f'pet({x}, {y}, {pose});')
def star(x,y,c='violet'):
    rect(x+4,y,4,12,c);rect(x,y+4,12,4,c)
def heart(x,y,c='rose',s=3):
    for row,(left,width) in enumerate([(1,2),(0,7),(0,7),(1,5),(2,3),(3,1)]):
        if row==0:rect(x+s,y,2*s,s,c);rect(x+4*s,y,2*s,s,c)
        else:rect(x+left*s,y+row*s,width*s,s,c)
def palette_chip(x,y,i):
    for n,c in enumerate(['pink','mint','lav','butter']):
        if n==i:rect(x,y,48,48,'line');rect(x+4,y+4,40,40,c)
    with when(f'pet_color == {i}'):
        rect(x,y,48,3,'ink');rect(x,y+45,48,3,'ink');rect(x,y,3,48,'ink');rect(x+45,y,3,48,'ink')
def bar(x,y,value,label,night=False):
    fg='white' if night else 'ink'
    text(x,y-3,label,fg,2);num(x+145,y+2,value,3,fg,1);text(x+169,y+2,'%',fg,1)
    rect(x,y+17,176,12,'nightline' if night else 'line')
    with when(f'{value} >= 80'):rect(x,y+17,f'barwidth({value})',12,'green')
    with otherwise():
        with when(f'{value} >= 50'):rect(x,y+17,f'barwidth({value})',12,'yellow')
        with otherwise():
            with when(f'{value} >= 20'):rect(x,y+17,f'barwidth({value})',12,'orange')
            with otherwise():
                with when(f'blink && {value} > 0'):rect(x,y+17,f'barwidth({value})',12,'red')
                with when(f'{value} == 0'):rect(x,y+17,2,12,'red')
def name(x,y,c='ink',scale=2):
    for i in range(6):char(x+i*8*scale,y,f'namechar(name_chars, {i})',c,scale)
def switch_id(x,y,n,c='ink',scale=2):
    text(x,y,'SW',c,scale);num(x+16*scale,y,n,2,c,scale)
def op(x,y,v,scale=2):
    for i,t in enumerate(['AND','OR ','XOR']):
        with when(f'{v} == {i}'):text(x,y,t,'ink',scale)
    with when(f'{v} == 3'):text(x,y,'???','red',scale)
def main(sleep):
    fg='white' if sleep else 'ink'; bg='night' if sleep else 'cream'; fill='nightcard' if sleep else 'paper'; border='nightline' if sleep else 'line'
    rect(0,0,640,480,bg)
    card(14,14,612,101,fill,border,not sleep)
    heart(28,26,'pink',2);name(52,22,fg,2)
    text(480,25,'DAY',fg,1);num(514,23,'age_days',5,fg,1)
    for x,v,l in [(30,'hunger','HUNGER'),(232,'happiness','HAPPINESS'),(434,'health','HEALTH')]:bar(x,64,v,l,sleep)
    # Ambient decoration and pet shadow
    if sleep:
        rect(76,145,4,4,'butter');rect(560,161,3,3,'white');star(110,220,'lav');star(532,268,'lav')
        text(396,175,'Z', 'lav',2)
        with when('blink'):text(419,151,'ZZ','lav',2)
    else:
        star(86,162,'line');star(530,298,'line');rect(103,311,5,5,'pink');rect(551,183,5,5,'mint')
    rect(260,323,120,5,'nightcard' if sleep else 'line');rect(276,328,88,3,'nightcard' if sleep else 'line')
    with when('anim_id == 5 && blink && game_state == 2'):pet(256,171)
    with otherwise():pet(256,192)
    # overlays stay visible even when an action sprite is selected
    if not sleep:
        with when('dizzy_active'):
            with when('blink'):star(246,187);star(380,173,'butter')
            with otherwise():star(270,163,'butter');star(398,204)
        with when('temp_level == 2'):
            rect(375,222,6,13,'blue');rect(371,228,14,9,'blue');rect(375,237,6,3,'blue')
        with when('temp_level == 1'):
            text(392,214,'!','orange',2)
        for i,t in enumerate(['HAPPY','HUNGRY','SICK','DIZZY','SLEEPY']):
            with when(f'emotion == {i}'):text(320-len(t)*4,342,t,'muted',1)
    else:text(288,342,'SLEEPING','lav',1)
    with when('critical_active'):
        card(187,126,266,34,'pinkbg','rose',False)
        text(202,135,'CRITICAL','red',1);num(303,131,'countdown_sec',2,'red',2);text(341,135,'SEC','red',1)
    # Four care actions on the gameplay screen; pet color is selected in SETUP.
    for i,(label,icon,c) in enumerate([('FEED','F','butter'),('PLAY','P','blue'),('MEDICINE','+','mint'),('SLEEP','Z','lav')]):
        # Four 120px cards plus 3px gaps: x=76 centers the 489px group on 640px.
        x=76+i*123;card(x,377,120,68,fill,border,not sleep)
        with when(f'menu_sel == {i}'):
            rect(x+3,380,114,3,'rose');rect(x+3,439,114,3,'rose');rect(x+3,383,3,56,'rose');rect(x+114,383,3,56,'rose')
        rect(x+48,386,24,23,c);text(x+52,390,icon,'ink',2)
        if label == 'MEDICINE':text_tall(x+28,414,label,fg)
        else:text(x+(120-len(label)*16)//2,418,label,fg,2)
        if sleep and i in (0,1):rect(x+12,416,96,12,'nightcard');text(x+28,418,'LOCKED','gray',1)
    text(20,459,'LEFT / RIGHT: MENU',fg,1);text(240,459,'BTNC: SELECT',fg,1);text(450,459,'HOLD BTNU: FAST',fg,1)
def scene():
    # title
    with when('game_state == 0'):
        rect(0,0,640,480,'cream');rect(0,0,640,12,'pink')
        text(32,28,'CPE222 / GROUP 6','rose2',1);text(488,28,'FPGA EDITION','muted',1)
        star(102,98,'mint');star(522,130,'pink');star(123,300,'butter');star(520,288,'lav')
        text(192,81,'SENSEPET','ink',4);text(160,132,'A DIGITAL PET THAT SENSES THE REAL WORLD','muted',1)
        card(224,161,192,165,'pinkbg','line');pet(256,176,'0')
        card(156,348,328,56,'pink','rose');text(200,367,'START ADVENTURE','ink',2)
        text(280,422,'PRESS BTNC','rose2',1)
        text(178,459,'NEXYS A7  /  VGA 640X480','muted',1)
    with when('game_state == 1'):
        rect(0,0,640,480,'cream');rect(0,0,640,12,'pink');text(24,28,'SENSEPET / CUSTOMIZE','rose2',1)
        text(176,62,'CUSTOMIZE YOUR PET','ink',2)
        text(144,96,'CHOOSE A NAME AND YOUR FAVORITE PASTEL COLOR','muted',1)
        card(24,131,206,274,'pinkbg','line');name(78,157,'ink',2);pet(63,205,'0')
        card(246,131,370,274,'paper','line')
        with when('setup_phase == 0'):text(264,148,'STEP 1 / 2  PET NAME','rose2',1)
        with otherwise():text(264,148,'STEP 2 / 2  PET COLOR','rose2',1)
        for i in range(6):
            x=264+i*55;rect(x,177,49,49,'line');rect(x+2,179,45,45,'cream');char(x+9,186,f'namechar(name_chars, {i})','ink',4)
            with when(f'setup_phase == 0 && name_cursor == {i} && blink'):rect(x+5,220,39,3,'rose')
        text(264,247,'PASTEL COLOR PALETTE','muted',1)
        for i in range(4):palette_chip(265+i*82,266,i)
        card(264,335,333,43,'pink','rose',False)
        with when('setup_phase == 0'):text(342,349,'NEXT: COLOR','ink',2)
        with otherwise():text(316,349,'START PLAYING','ink',2)
        with when('setup_phase == 0'):text(36,425,'LEFT / RIGHT: CURSOR   UP / DOWN: LETTER   BTNC: NEXT','muted',1)
        with otherwise():text(116,425,'LEFT / RIGHT: COLOR   BTNC: START','muted',1)
        text(220,459,'CREATE YOUR LITTLE FRIEND','rose2',1)
    with when('game_state == 2'):main(False)
    with when('game_state == 3'):main(True)
    with when('game_state == 4'):
        rect(0,0,640,480,'pinkbg');rect(0,0,640,12,'rose')
        card(14,20,612,52,'paper','line');heart(27,35,'rose',3);text(57,35,'ICU RESCUE UNIT','rose2',2)
        text(354,31,'ROUND','muted',1);num(411,28,'icu_round + 1',1,'rose2',2);text(428,28,'/3','rose2',2)
        for i in range(3):
            rect(556+i*18,39,12,12,'line')
            with when(f'icu_round >= {i}'):rect(558+i*18,41,8,8,'rose')
        card(14,88,182,204,'paper','line');pet(24,101,'18')
        # IV stand and bag, plus heartbeat trace below patient
        rect(172,112,3,109,'muted');rect(159,220,29,3,'muted');rect(161,112,23,43,'line');rect(163,114,19,39,'blue');rect(165,122,14,2,'muted');rect(165,132,12,2,'muted');rect(165,142,10,2,'muted');rect(171,154,2,25,'muted');rect(151,177,22,2,'muted')
        rect(25,238,160,40,'pinkbg');rect(31,257,147,2,'lav')
        with when('blink'):
            rect(56,249,4,15,'violet');rect(60,244,5,7,'violet');rect(65,244,4,27,'violet');rect(69,268,6,4,'violet');rect(75,257,10,3,'violet');rect(109,247,4,18,'violet');rect(113,243,5,7,'violet');rect(118,243,4,29,'violet');rect(122,269,5,4,'violet');rect(127,257,11,3,'violet')
        with otherwise():rect(31,257,147,3,'violet')
        card(207,88,419,204,'paper','line');text(224,104,'DIGITAL LOGIC CHALLENGE','rose2',1);rect(221,125,391,91,'pinkbg')
        with when('expr_nvars == 1'):
            switch_id(326,160,'expr_v0');text(406,160,'=');num(438,160,'expr_target',1)
        with when('expr_nvars == 2'):
            switch_id(241,160,'expr_v0');op(321,160,'expr_op1');switch_id(385,160,'expr_v1');text(465,160,'=');num(497,160,'expr_target',1)
        with when('expr_nvars == 3'):
            text(248,137,'(');switch_id(264,137,'expr_v0');op(344,137,'expr_op1');switch_id(408,137,'expr_v1');text(472,137,')');op(280,179,'expr_op2');switch_id(344,179,'expr_v2');text(424,179,'=');num(456,179,'expr_target',1)
        with when('expr_nvars == 0'):text(248,163,'PREPARING PUZZLE','muted',2)
        text(224,228,'SET THE HIGHLIGHTED SWITCHES TO MATCH.','muted',1);text(224,246,'ONLY SWITCHES IN THE EXPRESSION COUNT.','muted',1);text(224,266,'BTNC: CONFIRM ANSWER','rose2',1)
        card(14,309,612,113,'switch','muted',False)
        for i in range(16):
            x=17+i*38;n=15-i
            with when(f'(expr_nvars >= 1 && expr_v0 == {n}) || (expr_nvars >= 2 && expr_v1 == {n}) || (expr_nvars == 3 && expr_v2 == {n})'):rect(x,314,36,103,'switch2');rect(x,314,36,3,'butter')
            text(x+2,324,f'SW{n:02d}','white',1);rect(x+9,341,18,39,'dark')
            with when(f'((sw >> {n}) & 1) == 1'):rect(x+12,344,12,15,'mint');text(x+14,388,'1','mint',1)
            with otherwise():rect(x+12,362,12,15,'gray');text(x+14,388,'0','white',1)
        text(114,444,'THREE CORRECT ANSWERS SAVE YOUR PET','rose2',1)
        text(168,459,'ONE WRONG ANSWER = GAME OVER','muted',1)
    with when('game_state == 5'):
        rect(0,0,640,480,'pinkbg');rect(0,0,640,12,'rose');text(176,70,'GAME OVER','ink',4)
        card(224,136,192,172,'paper','line');pet(256,153,'7');name(272,321,'rose2',2)
        text(160,352,'EVERY LITTLE FRIEND LEAVES A MEMORY','muted',1)
        card(152,383,336,55,'pink','rose');text(256,401,'NEW GAME','ink',2);text(240,451,'PRESS BTNC: NEW GAME','rose2',1)
    with when('game_state > 5'):text(168,224,'INVALID GAME STATE','red',2)
scene()
# Renderer port list is taken from the team's exact video_top contract. Coordinates are local.
contract=(ROOT/'reference/video_top.contract.txt').read_text()
header=contract[contract.index('module video_top ('):contract.index('    // TODO')]
inputs=header[header.index('    input'):header.index('    // VGA')]
# renderer receives the state snapshot from video_top (same names and types)
inputs=inputs[inputs.index('    // สถานะเกม'):]
# drop original trailing comma? retained because following output
rtl='''// Generated by tools/make_scene.py. Edit the scene source, not this file.
// Three 100MHz stages: scene select, glyph lookup, synchronous ROM.
// RGB and sync are valid before the next pix_ce (four clocks/pixel).
`timescale 1ns/1ps
`default_nettype none
`include "sensepet_defs.vh"
module renderer (
    input wire clk, rst, active, blink,
    input wire [9:0] x, y,
'''+inputs+'''    output wire [11:0] rgb
);
    reg [11:0] bg, fg;
    reg font_on, sprite_on;
    reg [7:0] label_id;
    reg [4:0] label_index;
    reg [6:0] glyph_code;
    reg [2:0] gx, gy;
    reg [14:0] sprite_addr;
    reg [4:0] pose_id;
    reg [11:0] palette_body;
    reg [255:0] label_bits;
    wire [7:0] font_row;
    wire [1:0] sprite_pixel;
    // Stage 1 registers: select a single text cell, sprite address and background.
    reg [11:0] bg_s1, fg_s1, body_s1, bg_s2, fg_s2, body_s2;
    reg fo_s1, so_s1, ac_s1, fo_s2, so_s2, ac_s2;
    reg [7:0] label_s1;
    reg [4:0] index_s1;
    reg [6:0] glyph_s1;
    reg [2:0] gx_s1, gy_s1, gx_s2;
    reg [14:0] sprite_s1, sprite_s2;
    reg [9:0] font_s2;
    reg [11:0] bg_d, fg_d, body_d;
    reg font_on_d, sprite_on_d, active_d;
    reg [2:0] gx_d;
    function [6:0] digit;
        input integer value, place;
        begin digit = 7'd48 + ((value / place) % 10); end
    endfunction
    function [6:0] namechar;
        input [29:0] chars;
        input integer idx;
        reg [4:0] code;
        begin
            code = chars[idx*5 +: 5];
            namechar = (code >= 1 && code <= 26) ? (7'd64 + code) : 7'd32;
        end
    endfunction
    function integer barwidth;
        input [6:0] value;
        begin barwidth = (value > 100) ? 176 : (176 * value) / 100; end
    endfunction
    task draw_rect;
        input integer left, top, width, height;
        input [11:0] color;
        begin
            if ((x >= left) && (x < left+width) && (y >= top) && (y < top+height)) begin
                bg = color; font_on = 0; sprite_on = 0;
            end
        end
    endtask
    task draw_label;
        input integer left, top, scale, length;
        input [7:0] id;
        input [11:0] color;
        integer u, v;
        begin
            if ((x >= left) && (x < left+length*8*scale) && (y >= top) && (y < top+8*scale)) begin
                u = (x-left)/scale; v = (y-top)/scale;
                font_on = 1; label_id = id; label_index = u/8;
                gx = u%8; gy = v%8; fg = color;
            end
        end
    endtask
    task draw_label_tall;
        input integer left, top, length;
        input [7:0] id;
        input [11:0] color;
        integer u, v;
        begin
            if ((x >= left) && (x < left+length*8) && (y >= top) && (y < top+16)) begin
                u = x-left; v = (y-top)/2;
                font_on = 1; label_id = id; label_index = u/8;
                gx = u%8; gy = v; fg = color;
            end
        end
    endtask
    task draw_char;
        input integer left, top, scale;
        input [6:0] code;
        input [11:0] color;
        begin
            if ((x >= left) && (x < left+8*scale) && (y >= top) && (y < top+8*scale)) begin
                font_on = 1; label_id = 0; glyph_code = code;
                gx = (x-left)/scale; gy = (y-top)/scale; fg = color;
            end
        end
    endtask
    task draw_pet;
        input integer left, top;
        input [4:0] pose;
        reg [4:0] sx, sy;
        begin
            if ((x >= left) && (x < left+128) && (y >= top) && (y < top+128)) begin
                sx = (x-left)/4; sy = (y-top)/4;
                sprite_on = 1; sprite_addr = {pose,sy,sx};
            end
        end
    endtask
    always @* begin
        case (pet_color)
            `COLOR_PINK: palette_body = `RGB_PINK;
            `COLOR_MINT: palette_body = `RGB_MINT;
            `COLOR_LAVENDER: palette_body = `RGB_LAVENDER;
            default: palette_body = `RGB_BUTTER;
        endcase
        if (game_state == `ST_SLEEP) pose_id = 5'd4;
        else if (game_state == `ST_DEAD) pose_id = 5'd7;
        else if (game_state == `ST_ICU) pose_id = 5'd18;
        else if (anim_id >= `ANIM_EAT && anim_id <= `ANIM_JUMP)
            pose_id = 5'd8 + ((anim_id-1)*2) + blink;
        else if (temp_level == `TEMP_HOT) pose_id = 5'd6;
        else if (emotion == `EMO_SICK) pose_id = 5'd2;
        else if (temp_level == `TEMP_WARM) pose_id = 5'd5;
        else if (emotion <= `EMO_SLEEPY) pose_id = {2'b00, emotion};
        else pose_id = 5'd0;
    end
    // Ordered painter: opaque boxes clear earlier overlays. One pet and one font
    // read per pixel; layout avoids overlapping independent transparent layers.
    always @* begin
        bg = 12'h000; fg = 12'h533; font_on = 0; sprite_on = 0;
        label_id = 0; label_index = 0; glyph_code = 7'd32; gx = 0; gy = 0; sprite_addr = 0;
        if (active && x < 640 && y < 480) begin
'''+ '\n'.join('        '+v for v in V)+'''
        end
    end
    always @* begin
        case (label_s1)
'''+ '\n'.join(f"            8'd{id}: label_bits = 256'h{t.encode().ljust(32,b' ').hex()}; // {t}" for t,id in labels.items())+'''
            default: label_bits = 256'h2020202020202020202020202020202020202020202020202020202020202020;
        endcase
    end
    wire [6:0] selected_glyph = (label_s1 == 0) ? glyph_s1 : label_bits[255-index_s1*8 -: 8];
    font_rom u_font (.clk(clk), .addr(font_s2), .data(font_row));
    sprite_rom u_sprite (.clk(clk), .addr(sprite_s2), .data(sprite_pixel));
    always @(posedge clk) begin
        if (rst) begin
            bg_s1<=0; fg_s1<=0; body_s1<=0; fo_s1<=0; so_s1<=0; ac_s1<=0;
            label_s1<=0; index_s1<=0; glyph_s1<=0; gx_s1<=0; gy_s1<=0; sprite_s1<=0;
            bg_s2<=0; fg_s2<=0; body_s2<=0; fo_s2<=0; so_s2<=0; ac_s2<=0;
            gx_s2<=0; font_s2<=0; sprite_s2<=0;
            bg_d<=0; fg_d<=0; body_d<=0; font_on_d<=0; sprite_on_d<=0; active_d<=0; gx_d<=0;
        end else begin
            // Scene selection -> registered glyph and coordinates.
            bg_s1<=bg; fg_s1<=fg; body_s1<=palette_body;
            fo_s1<=font_on; so_s1<=sprite_on; ac_s1<=active;
            label_s1<=label_id; index_s1<=label_index; glyph_s1<=glyph_code;
            gx_s1<=gx; gy_s1<=gy; sprite_s1<=sprite_addr;
            // Lookup label character -> registered ROM addresses.
            bg_s2<=bg_s1; fg_s2<=fg_s1; body_s2<=body_s1;
            fo_s2<=fo_s1; so_s2<=so_s1; ac_s2<=ac_s1;
            gx_s2<=gx_s1; font_s2<={selected_glyph,gy_s1}; sprite_s2<=sprite_s1;
            // Synchronous ROM reads the same stage-2 addresses at this edge.
            bg_d<=bg_s2; fg_d<=fg_s2; body_d<=body_s2;
            font_on_d<=fo_s2; sprite_on_d<=so_s2; active_d<=ac_s2; gx_d<=gx_s2;
        end
    end
    wire [11:0] sprite_rgb = (sprite_pixel == 1) ? body_d : ((sprite_pixel == 2) ? 12'h533 : 12'hFE9);
    assign rgb = !active_d ? 12'h000 :
        ((font_on_d && font_row[7-gx_d]) ? fg_d :
        ((sprite_on_d && sprite_pixel != 0) ? sprite_rgb : bg_d));
endmodule
`default_nettype wire
'''
(ROOT/'rtl/m2_video/renderer.v').write_text(rtl)
# Canvas uses exactly the same layout calls and bitmap data; no web font used for monitor content.
js='''/* Generated by tools/make_scene.py; same layout/ROM data as renderer.v. */
function drawScene(ctx, s) {
    const {game_state,setup_phase,hunger,happiness,health,emotion,menu_sel,pet_color,name_chars,name_cursor,anim_id,dizzy_active,temp_level,critical_active,countdown_sec,age_days,icu_round,expr_nvars,expr_v0,expr_v1,expr_v2,expr_op1,expr_op2,expr_target,sw,blink}=s;
    const colors=['F9C','9EC','CAF','FE9'];
    const body=colors[pet_color]||colors[0];
    const pose_id=game_state===3?4:game_state===5?7:game_state===4?18:anim_id>=1&&anim_id<=5?8+(anim_id-1)*2+Number(blink):temp_level===2?6:emotion===2?2:temp_level===1?5:emotion<=4?emotion:0;
    const digit=(value,place)=>48+Math.floor(value/place)%10;
    const namechar=(chars,i)=>{const code=(chars>>>(5*i))&31;return code>=1&&code<=26?64+code:32;};
    const barwidth=value=>Math.floor(176*Math.min(100,value)/100);
    function rect(x,y,w,h,c) { if(w<=0||h<=0)return; ctx.fillStyle='#'+c;ctx.fillRect(x,y,w,h); }
    function glyph(x,y,scale,code,c){for(let r=0;r<8;r++){const bits=FONT[code*8+r]||0;for(let k=0;k<8;k++)if(bits&(128>>k))rect(x+k*scale,y+r*scale,scale,scale,c);}}
    function text(x,y,scale,t,c){for(let i=0;i<t.length;i++)glyph(x+i*8*scale,y,scale,t.charCodeAt(i),c);}
    function textTall(x,y,t,c){for(let i=0;i<t.length;i++){const code=t.charCodeAt(i);for(let r=0;r<8;r++){const bits=FONT[code*8+r]||0;for(let k=0;k<8;k++)if(bits&(128>>k))rect(x+i*8+k,y+r*2,1,2,c);}}}
    function pet(x,y,pose){for(let j=0;j<32;j++)for(let i=0;i<32;i++){const p=SPRITES[pose*1024+j*32+i];if(p)rect(x+i*4,y+j*4,4,4,p===1?body:p===2?'533':'FE9');}}
    rect(0,0,640,480,'000');
'''+ '\n'.join(J)+ '\n}\n'
(ROOT/'preview/scene.js').write_text(js)
print(f'Generated {len(V)} scene statements and {len(labels)} static labels')
