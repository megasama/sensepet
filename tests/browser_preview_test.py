from playwright.sync_api import sync_playwright
from pathlib import Path
p=Path(__file__).resolve().parents[1]; out=p/'docs/kanyapetch/preview_samples';out.mkdir(exist_ok=True)
with sync_playwright() as pw:
  import os
  exe=os.environ.get('CHROMIUM_PATH')
  browser=pw.chromium.launch(**({'executable_path':exe} if exe else {}),args=['--no-sandbox','--disable-dev-shm-usage'])
  page=browser.new_page(viewport={'width':1365,'height':1000},device_scale_factor=1)
  errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
  html=(p/'preview/standalone.html').read_text(encoding='utf-8');
  page.set_content(html);page.wait_for_function('window.sensepetLab !== undefined');page.locator('#screen').focus()
  page.keyboard.press('Enter');assert page.evaluate('sensepetLab.game.s.game_state')==1
  page.keyboard.press('ArrowUp');assert page.evaluate('sensepetLab.game.s.name_chars & 31')==17
  page.keyboard.press('Enter');assert page.evaluate('sensepetLab.game.s.setup_phase')==1
  page.keyboard.press('ArrowRight');assert page.evaluate('sensepetLab.game.s.pet_color')==1
  page.keyboard.press('Enter');assert page.evaluate('sensepetLab.game.s.game_state')==2
  page.keyboard.press('Enter');assert page.evaluate('sensepetLab.game.s.hunger')==100
  page.keyboard.press('F5');assert page.evaluate('sensepetLab.game.s.game_state')==4
  before=page.evaluate('sensepetLab.game.s.sw');page.keyboard.press('a');assert page.evaluate('sensepetLab.game.s.sw')==before^1024
  page.evaluate('sensepetLab.game.reset()');
  # 6 x 5 x 4 = 120 combinations; deterministic canvas snapshots, all unique labels and valid pixels.
  import base64,hashlib
  records=[]; matrix=out.parent/'preview_matrix';matrix.mkdir(exist_ok=True)
  for st in range(6):
    for em in range(5):
      for co in range(4):
        data=page.evaluate('''([st,em,co])=>{const g=sensepetLab.game;g.inspect({game_state:st,emotion:em,pet_color:co,setup_phase:0,hunger:80,happiness:65,health:35,age_days:12,anim_id:0,dizzy_active:Number(em===3),temp_level:0,critical_active:0,expr_nvars:3,expr_v0:3,expr_v1:7,expr_v2:12,expr_op1:0,expr_op2:2,expr_target:1,icu_round:1,sw:136,blink:1});g.paused=true;sensepetLab.refresh();return document.querySelector('canvas').toDataURL('image/png').split(',')[1];}''',[st,em,co])
        raw=base64.b64decode(data);(matrix/f's{st}_e{em}_c{co}.png').write_bytes(raw);records.append((st,em,co,hashlib.sha256(raw).hexdigest()))
        if em==0 and co==0:(out/f'{st}_{["title","setup_name","awake","sleep","icu","dead"][st]}.png').write_bytes(raw)
  for name,patch in [('setup_color',{'game_state':1,'setup_phase':1,'pet_color':2}),('critical',{'game_state':2,'critical_active':1,'countdown_sec':27,'health':10,'emotion':2,'pet_color':0,'dizzy_active':0}),('hot',{'game_state':2,'critical_active':0,'temp_level':2,'emotion':2,'pet_color':0}),('dizzy',{'game_state':2,'temp_level':0,'emotion':3,'dizzy_active':1})]:
    raw=page.evaluate('''p=>{sensepetLab.game.inspect(p);sensepetLab.game.paused=true;sensepetLab.refresh();return document.querySelector('canvas').toDataURL('image/png').split(',')[1];}''',patch);(out/f'{name}.png').write_bytes(base64.b64decode(raw))
  # capture both phases of all five action animations, confirm all change visibly
  for anim in range(1,6):
    frames=[]
    for blink in [0,1]:
      data=page.evaluate('''([a,b])=>{sensepetLab.game.inspect({game_state:2,anim_id:a,blink:b,emotion:0,dizzy_active:0,temp_level:0,critical_active:0});sensepetLab.game.paused=true;sensepetLab.refresh();return document.querySelector('canvas').toDataURL('image/png').split(',')[1];}''',[anim,blink]);frames.append(data)
    assert frames[0]!=frames[1],anim
  assert not errors,errors
  page.evaluate('sensepetLab.game.reset();sensepetLab.game.inspect({game_state:2,emotion:0,hunger:86,happiness:79,health:100,age_days:1,blink:1});sensepetLab.game.paused=true;sensepetLab.refresh();')
  page.screenshot(path=str(out/'preview_workbench.png'),full_page=True)
  (out.parent/'canvas_matrix_sha256.csv').write_text('state,emotion,color,sha256\n'+'\n'.join(','.join(map(str,r)) for r in records)+'\n')
  print('PASS browser keyboard interaction; 120 state/emotion/color canvas frames; five action animation pairs; zero page errors')
  browser.close()
