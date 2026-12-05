/* Keyboard/sensor fixture only. This is NOT the team's M1 game_core RTL.
   Outputs follow the exact video_top port contract. */
(function(root){
'use strict';
const clamp=v=>Math.max(0,Math.min(100,v));
const encodeName=a=>a.reduce((n,v,i)=>n+((v&31)*2**(i*5)),0);
class MockGame {
  constructor(random=Math.random){this.random=random;this.reset();}
  reset(){
    this.name=[16,21,12,19,5,0]; // PULSE, character zero in least significant bits
    this.s={game_state:0,setup_phase:0,hunger:80,happiness:80,health:80,emotion:0,menu_sel:0,pet_color:0,name_chars:encodeName(this.name),name_cursor:0,anim_id:0,dizzy_active:0,temp_level:0,critical_active:0,countdown_sec:0,age_days:0,icu_round:0,expr_nvars:0,expr_v0:0,expr_v1:0,expr_v2:0,expr_op1:0,expr_op2:0,expr_target:0,sw:0,blink:0};
    this.now=0;this.gameMs=0;this.ticks=0;this.animUntil=0;this.dizzyUntil=0;this.deadline=null;this.manualSleep=false;this.lastShake=-Infinity;this.message='Ready';this.paused=false;this.fixture=false;
  }
  begin(){this.s.game_state=2;this.s.setup_phase=0;this.s.hunger=this.s.happiness=this.s.health=80;this.ticks=0;this.gameMs=0;this.s.age_days=0;this.deadline=null;this.s.critical_active=0;this.s.countdown_sec=0;this.message='Game started';}
  isPlaying(){return this.s.game_state===2||this.s.game_state===3;}
  animate(id){this.s.anim_id=id;this.animUntil=this.now+2000;}
  action(){const s=this.s;if(s.anim_id)return;switch(s.menu_sel){
    case 0:if(s.game_state===2){s.hunger=clamp(s.hunger+20);this.animate(1);this.message='Feed +20';}else this.message='Feed locked while sleeping';break;
    case 1:if(s.game_state===2){s.happiness=clamp(s.happiness+15);this.animate(2);this.message='Play +15';}else this.message='Play locked while sleeping';break;
    case 2:s.health=clamp(s.health+25);this.animate(3);this.message='Medicine +25';break;
    case 3:if(s.game_state===2){s.game_state=3;this.manualSleep=true;this.message='Lights off';}break;
  }this.update();}
  button(k){const s=this.s;this.fixture=false;
    if(s.game_state===0){if(k==='C'){s.game_state=1;s.setup_phase=0;this.message='Set pet name';}}
    else if(s.game_state===1){if(s.setup_phase===0){if(k==='L'||k==='R')s.name_cursor=(s.name_cursor+(k==='R'?1:5))%6;
      if(k==='U'||k==='D'){let i=s.name_cursor;this.name[i]=(this.name[i]+(k==='U'?1:26))%27;s.name_chars=encodeName(this.name);}
      if(k==='C'){s.setup_phase=1;this.message='Choose pet color';}}
      else {if(k==='L'||k==='R')s.pet_color=(s.pet_color+(k==='R'?1:3))%4;if(k==='C')this.begin();}}
    else if(this.isPlaying()){if(s.anim_id===0){if(k==='L'||k==='R')s.menu_sel=(s.menu_sel+(k==='R'?1:3))%4;if(k==='C')this.action();}}
    else if(s.game_state===4){if(k==='C')this.submit();}
    else if(s.game_state===5&&k==='C'){this.reset();this.message='New game';}
    this.update();
  }
  shake(level,amount=12){this.fixture=false;const s=this.s;if(!this.isPlaying()||this.now-this.lastShake<300)return;this.lastShake=this.now;
    if(level===1){if(s.game_state===2)this.animate(4);this.message='Light shake';}
    if(level===2||(level===3&&s.game_state===3)){s.happiness=clamp(s.happiness+Math.max(5,Math.min(20,amount)));if(s.game_state===3){if(this.manualSleep||s.happiness>=80){s.game_state=2;this.manualSleep=false;this.animate(5);}}else this.animate(5);this.message='Medium shake: happiness increased';}
    else if(level===3){s.happiness=clamp(s.happiness-10);s.health=clamp(s.health-5);this.dizzyUntil=this.now+3000;this.message='Strong shake: dizzy';}
    this.update();
  }
  temperature(n){this.fixture=false;this.s.temp_level=Math.max(0,Math.min(2,n));this.message=['Normal temperature','Warm','Hot'][this.s.temp_level];this.update();}
  puzzle(){const s=this.s;let ids=Array.from({length:16},(_,i)=>i);for(let i=15;i>0;i--){let j=Math.floor(this.random()*(i+1));[ids[i],ids[j]]=[ids[j],ids[i]];}s.expr_nvars=1+Math.floor(this.random()*3);[s.expr_v0,s.expr_v1,s.expr_v2]=ids.slice(0,3);s.expr_op1=Math.floor(this.random()*3);s.expr_op2=Math.floor(this.random()*3);s.expr_target=Math.floor(this.random()*2);}
  enterICU(){const s=this.s;s.game_state=4;s.icu_round=0;s.critical_active=0;s.countdown_sec=0;this.deadline=null;s.anim_id=0;s.dizzy_active=0;this.dizzyUntil=0;this.puzzle();this.message='ICU: solve three expressions';}
  result(){const s=this.s,bit=n=>(s.sw>>n)&1,op=(a,b,o)=>o===0?(a&b):o===1?(a|b):(a^b);let r=bit(s.expr_v0);if(s.expr_nvars>=2)r=op(r,bit(s.expr_v1),s.expr_op1);if(s.expr_nvars===3)r=op(r,bit(s.expr_v2),s.expr_op2);return r;}
  toggle(n){if(n>=0&&n<16&&this.s.game_state===4)this.s.sw^=1<<n;}
  submit(){const s=this.s;if(s.expr_nvars<1||s.expr_nvars>3)return;if(this.result()!==s.expr_target){s.game_state=5;this.message='Wrong answer: game over';}
    else if(s.icu_round===2){for(const k of ['hunger','happiness','health'])s[k]=Math.max(50,s[k]);s.game_state=2;this.manualSleep=false;s.anim_id=0;this.message='Rescued!';this.update();}
    else {s.icu_round++;this.puzzle();this.message='Correct! Next round';}}
  oneTick(){const s=this.s;if(!this.isPlaying())return;this.ticks++;let t=this.ticks;const sleep=s.game_state===3;
    if(t%(sleep?12:6)===0)s.hunger=clamp(s.hunger-1);
    if(!sleep&&t%8===0)s.happiness=clamp(s.happiness-1);
    if((s.hunger<20||s.happiness<20)&&t%4===0)s.health=clamp(s.health-1);
    if(s.temp_level===2){if(!sleep&&t%5===0)s.happiness=clamp(s.happiness-1);if(t%10===0)s.health=clamp(s.health-1);}
    if(sleep&&t%10===0)s.health=clamp(s.health+1);
    s.age_days=Math.min(9999,Math.floor(t/60));this.update();
  }
  update(){const s=this.s;if(!this.fixture&&this.isPlaying()){
    s.dizzy_active=Number(this.now<this.dizzyUntil);
    if(Math.min(s.hunger,s.happiness,s.health)===0){this.enterICU();return;}
    if(Math.min(s.hunger,s.happiness,s.health)<20){if(this.deadline===null)this.deadline=this.now+30000;s.critical_active=1;s.countdown_sec=Math.max(0,Math.ceil((this.deadline-this.now)/1000));if(s.countdown_sec===0){this.enterICU();return;}}
    else {this.deadline=null;s.critical_active=0;s.countdown_sec=0;}
    if(s.game_state===2&&s.happiness<=25){s.game_state=3;this.manualSleep=false;s.anim_id=0;}
    else if(s.game_state===3&&!this.manualSleep&&s.happiness>=80)s.game_state=2;
    s.emotion=s.health<50||s.temp_level===2?2:s.dizzy_active?3:s.hunger<50?1:s.game_state===3?4:0;
  }}
  advance(ms,fast=false){if(this.paused)return;ms=Math.max(0,Math.min(ms,1000));this.now+=ms;this.s.blink=Number(Math.floor(this.now/250)%2===1);if(this.fixture)return;
    if(this.s.anim_id&&this.now>=this.animUntil)this.s.anim_id=0;
    if(this.isPlaying()){this.gameMs+=ms*(fast?20:1);while(this.gameMs>=1000&&this.isPlaying()){this.gameMs-=1000;this.oneTick();}this.update();}}
  // Direct port fixture mode. Allows any combination for M2 testing without M1 logic.
  inspect(p){this.fixture=true;this.paused=false;Object.assign(this.s,p);this.message='Direct port fixture (game rules bypassed)';}
}
root.MockGame=MockGame;root.encodeName=encodeName;
if(typeof module!=='undefined')module.exports={MockGame,encodeName};
})(typeof globalThis!=='undefined'?globalThis:this);
