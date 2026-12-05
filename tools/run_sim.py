"""Windows / Linux / macOS RTL simulation. Requires iverilog and vvp on PATH.
Run from VS Code terminal: python tools/run_sim.py sync | frame [+key=value ...]
"""
from pathlib import Path
import argparse, shutil, subprocess, sys, struct, zlib
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build'; RTL=ROOT/'rtl'; MEM=RTL/'m2_video/mem'

def ppm_to_png(src,dst):
    data=src.read_text().split()
    if data[:4]!=['P3','640','480','255']:raise ValueError('Invalid P3 VGA frame header')
    raw=bytes(map(int,data[4:]));
    if len(raw)!=640*480*3:raise ValueError('Incomplete VGA frame')
    def chunk(t,p):return struct.pack('>I',len(p))+t+p+struct.pack('>I',zlib.crc32(t+p)&0xffffffff)
    scan=b''.join(b'\0'+raw[y*1920:(y+1)*1920] for y in range(480))
    dst.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',640,480,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(scan))+chunk(b'IEND',b''))

def executable(name):
    path=shutil.which(name)
    if not path:raise RuntimeError(f'{name} not found on PATH. Install Icarus Verilog for Windows or use WSL; see README.md.')
    return path

def run(kind,args=(),quiet=False):
    iverilog=executable('iverilog'); vvp=executable('vvp'); BUILD.mkdir(exist_ok=True)
    tb='tb_vga_sync' if kind=='sync' else 'tb_frame_dump'
    sources=[RTL/'common/clock_tick_gen.v', *sorted((RTL/'m2_video').glob('*.v')),ROOT/'sim/m2_video'/f'{tb}.v']
    out=BUILD/(tb+'.vvp')
    for f in MEM.glob('*.mem'):shutil.copyfile(f,BUILD/f.name)
    cmd=[iverilog,'-g2012','-Wall','-I',str(RTL/'include'),'-s',tb,'-o',str(out),*map(str,sources)]
    # recompile to guarantee source changes are picked up
    subprocess.run(cmd,cwd=ROOT,check=True,timeout=120,capture_output=quiet,text=True)
    if kind=='frame':(BUILD/'frame.ppm').unlink(missing_ok=True);(BUILD/'frame.png').unlink(missing_ok=True)
    subprocess.run([vvp,'-n',str(out),*args],cwd=BUILD,check=True,timeout=900,capture_output=quiet,text=True)
    if kind=='frame':
        ppm_to_png(BUILD/'frame.ppm',BUILD/'frame.png')
        if not quiet:print('Actual Verilog frame:', BUILD/'frame.png')
        return BUILD/'frame.png'

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('kind',choices=['sync','frame']);parser.add_argument('args',nargs='*');a=parser.parse_args()
    try:run(a.kind,a.args)
    except Exception as e:print(f'ERROR: {e}',file=sys.stderr);sys.exit(1)
