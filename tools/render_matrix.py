"""Run actual Verilog frame capture for the six states x five emotions x four colors.
Requires Icarus Verilog. Can be slow. Use --limit for a small smoke test.
"""
import argparse,shutil,itertools
from run_sim import ROOT,run
p=argparse.ArgumentParser();p.add_argument('--limit',type=int,default=120);a=p.parse_args()
out=ROOT/'docs/kanyapetch/rtl_frames';out.mkdir(parents=True,exist_ok=True)
for st,em,co in itertools.islice(itertools.product(range(6),range(5),range(4)),max(0,a.limit)):
    dest=out/f's{st}_e{em}_c{co}.png'
    if dest.exists():continue
    result=run('frame',[f'+state={st}',f'+emo={em}',f'+color={co}','+blink=1']);shutil.copyfile(result,dest)
    print('Saved',dest.name,flush=True)
