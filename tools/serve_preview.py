"""Localhost only; serves browser preview and optional real RTL snapshots."""
import argparse,json,threading,webbrowser,sys
from http.server import SimpleHTTPRequestHandler,ThreadingHTTPServer
from run_sim import ROOT,run
from functools import partial
ALLOWED={'state':7,'setup':1,'hunger':100,'happiness':100,'health':100,'emo':7,'menu':7,'color':3,'name':(1<<30)-1,'cursor':7,'anim':7,'dizzy':1,'temp':3,'crit':1,'countdown':63,'age':16383,'round':3,'nvars':3,'v0':15,'v1':15,'v2':15,'op1':3,'op2':3,'target':1,'sw':65535,'blink':1}
LOCK=threading.Lock()
class Handler(SimpleHTTPRequestHandler):
    def do_POST(self):
        if self.path!='/rtl-frame':self.send_error(404);return
        try:
            n=int(self.headers.get('Content-Length','0'))
            if not 0<n<=4096:raise ValueError('Invalid request size')
            p=json.loads(self.rfile.read(n));
            if not isinstance(p,dict) or set(p)-set(ALLOWED):raise ValueError('Unknown frame argument')
            for k,v in p.items():
                if type(v) is not int or not 0<=v<=ALLOWED[k]:raise ValueError(f'Invalid {k}')
            with LOCK:
                path=run('frame',[f'+{k}={v}' for k,v in p.items()],quiet=True);raw=path.read_bytes()
            self.send_response(200);self.send_header('Content-Type','image/png');self.send_header('Content-Length',str(len(raw)));self.end_headers();self.wfile.write(raw)
        except Exception as e:
            msg=str(e)
            if getattr(e,'stderr',None):msg+='\n'+str(e.stderr)[-3000:]
            if getattr(e,'stdout',None):msg+='\n'+str(e.stdout)[-2000:]
            self.send_error(500,msg[:500])
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--port',type=int,default=8765);p.add_argument('--no-browser',action='store_true');a=p.parse_args()
    server=ThreadingHTTPServer(('127.0.0.1',a.port),partial(Handler,directory=str(ROOT/'preview')))
    url=f'http://127.0.0.1:{a.port}/';print('Open',url,flush=True)
    if not a.no_browser:webbrowser.open(url)
    try:server.serve_forever()
    except KeyboardInterrupt:pass
    finally:server.server_close()
