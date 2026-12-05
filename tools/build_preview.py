"""Create a self-contained HTML for offline Windows keyboard use (no Python needed at runtime)."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]; P=ROOT/'preview'
s=(P/'index.html').read_text(encoding='utf-8')
s=s.replace('<link rel="stylesheet" href="style.css">','<style>\n'+(P/'style.css').read_text(encoding='utf-8')+'\n</style>')
for n in ('assets.js','scene.js','game.js','ui.js'):
    s=s.replace(f'<script src="{n}"></script>','<script>\n'+(P/n).read_text(encoding='utf-8')+'\n</script>')
(P/'standalone.html').write_text(s,encoding='utf-8');print('Created preview/standalone.html')
