#!/usr/bin/env python3
"""Extract Arabic UI segments (numbers normalised to #) from source files.
Usage: python3 tools/i18n_extract.py [files...]  → prints JSON list of {k, files}"""
import re,sys,json,pathlib
R=pathlib.Path(__file__).resolve().parents[1]
AR=re.compile(r'[؀-ۿ][؀-ۿ\s،؛؟ً-ْ\-:0-9%+.()/«»!]*[؀-ۿ]|[؀-ۿ]')
def norm(t):return re.sub(r'[0-9٠-٩]+(?:[.,][0-9]+)?','#',re.sub(r'\s+',' ',t.strip()))
def segs(text):return {norm(m) for m in AR.findall(text) if len(m.strip())>1}
if __name__=='__main__':
    files=sys.argv[1:] or ['src/ux/shell.js','src/ux/onboard.js','src/ux/advisor.js','src/ux/progress.js']
    out={}
    for f in files:
        for k in segs((R/f).read_text(encoding='utf-8')):out.setdefault(k,[]).append(f)
    json.dump(sorted(out),sys.stdout,ensure_ascii=False,indent=0)
