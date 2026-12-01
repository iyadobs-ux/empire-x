#!/usr/bin/env python3
"""Inline src/ux/ds.css + src/ux/shell.js into src/game.html between UX2 markers.
Usage: python3 tools/sync_ux.py [--check]"""
import sys,re,pathlib
R=pathlib.Path(__file__).resolve().parents[1]/'src'
g=R/'game.html';h=g.read_text(encoding='utf-8')
blk='<!--UX2_BEGIN--><style id="ux-ds">\n'+(R/'ux'/'ds.css').read_text(encoding='utf-8')+'</style><script id="ux-shell">\n'+(R/'i18n'/'en.js').read_text(encoding='utf-8')+''.join((R/'ux'/n).read_text(encoding='utf-8') for n in ('i18n.js','shell.js','onboard.js','advisor.js','progress.js'))+'</script><!--UX2_END-->'
pat=re.compile(r'<!--UX2_BEGIN-->.*?<!--UX2_END-->',re.S)
new=pat.sub(lambda m:blk,h,1) if pat.search(h) else h.replace('</body>',blk+'</body>',1)
if '--check' in sys.argv:
    sys.exit(0 if new==h else 'game.html out of sync with src/ux — run tools/sync_ux.py')
g.write_text(new,encoding='utf-8');print('synced',len(new))
