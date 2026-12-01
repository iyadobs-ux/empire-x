#!/usr/bin/env python3
"""Export Arabic UI segments still missing an English translation, for external translation.
Output: docs/i18n/missing_strings.json  (+ summary on stdout). Keys are the same normalised
segments the runtime looks up (numbers → '#'), so translations merge back into src/i18n/en.js."""
import re,json,hashlib,pathlib,collections
R=pathlib.Path(__file__).resolve().parents[1]
FILES=['src/game.html','deploy/cloud.template.js','deploy/social.js']
AR=re.compile(r'[؀-ۿ][؀-ۿ\s،؛؟ً-ْ\-:0-9%+.()/«»!]*[؀-ۿ]|[؀-ۿ]')
NUM=re.compile(r'[0-9٠-٩]+(?:[.,][0-9]+)?')
def norm(t):return NUM.sub('#',re.sub(r'\s+',' ',t.strip()))
# existing dictionary keys
en=(R/'src/i18n/en.js').read_text(encoding='utf-8');have=set(re.findall(r'"((?:[^"\\]|\\.)*)":"',en))
# screen mapping from enclosing function names (vXxx → screen id)
SCR={'vState':'state','vCity':'city','vDec':'dec','vMis':'mis','vNotes':'notes','vEco':'eco','vBud':'bud','vBank':'bank','vBourse':'bourse','vBiz':'biz','vInd':'ind','vInfra':'infra','vMega':'mega','vTour':'tour','vStore':'store','vShop':'shop','vRsv':'rsv','vRsc':'rsc','vArmy':'army','vSecx':'secx','vIntel':'intel','vMap':'map','vDip':'dip','vOrg':'org','vEv':'ev','vWev':'ev','vRank':'rank','vSeason':'season','vCab':'cab','vPres':'pres','vParl':'parl','vPol':'pol','vMedia':'media','vCal':'cal','vSport':'sport','vSet':'set','showAway':'away_report','tut':'tutorial','head':'top_bar','dash':'state','cmdCenter':'state','vWin':'rank','vNews':'state'}
DATA=re.compile(r'(?:const|var|let)\s+([A-Z][A-Z0-9_]{0,10})\s*=\s*[\[{]')
out=collections.OrderedDict();stats=collections.Counter()
for f in FILES:
    src=(R/f).read_text(encoding='utf-8')
    # the inlined UX layer + dictionary are covered by tests/i18n.test.mjs; keep line numbers by blanking it
    src=re.sub(r'<!--UX2_BEGIN-->.*?<!--UX2_END-->',lambda m:re.sub(r'[^\n]',' ',m.group(0)),src,flags=re.S)
    # positions of function definitions and data catalogs
    fns=[(m.start(),m.group(1)) for m in re.finditer(r'function\s+([A-Za-z_$][\w$]*)\s*\(',src)]
    fns+=[(m.start(),m.group(1)) for m in re.finditer(r'([A-Za-z_$][\w$]*)\s*=\s*(?:function\s*\(|\([^)]*\)\s*=>)',src)]
    dat=[(m.start(),m.group(1)) for m in DATA.finditer(src)];fns.sort();dat.sort()
    lines=[0]+[m.end() for m in re.finditer('\n',src)]
    import bisect
    for m in AR.finditer(src):
        raw=m.group(0)
        if len(raw.strip())<2:continue
        k=norm(raw);stats['occurrences']+=1
        if k in have or k in out:
            if k in out:out[k]['occurrences']+=1
            continue
        p=m.start();fi=bisect.bisect_right([x[0] for x in fns],p)-1;di=bisect.bisect_right([x[0] for x in dat],p)-1
        fn=fns[fi][1] if fi>=0 else None;dn=dat[di][1] if di>=0 else None
        # inside a data catalog if the catalog started after the enclosing function
        in_data=dn and (fi<0 or dat[di][0]>fns[fi][0]) and p-dat[di][0]<200000
        a,b=max(0,p-90),min(len(src),m.end()+90);ctx=src[a:b].replace('\n',' ')
        nums=NUM.findall(raw)
        out[k]={"key":"g."+hashlib.sha1(k.encode()).hexdigest()[:10],"ar":k,"ar_raw":raw.strip(),
          "file":f,"line":bisect.bisect_right(lines,p),"screen":(f"data:{dn}" if in_data else SCR.get(fn,'cloud_entry' if 'cloud' in f else 'social' if 'social' in f else (fn or 'global'))),
          "function":fn,"context":ctx,
          "placeholders":[{"#":i+1,"example":n} for i,n in enumerate(nums)],
          "variables":sorted(set(re.findall(r'\$\{([^}]{1,40})\}',ctx)))[:8],
          "html_tags":sorted(set(re.findall(r'</?([a-z][a-z0-9]*)',ctx)))[:10],
          "occurrences":1,"note":"Translate 'ar'. Keep every '#' (numbers, in order). Keep emoji. Do not translate HTML/JS in 'context'."}
items=list(out.values())
for x in items:stats['by_screen:'+x['screen'].split(':')[0]]+=1
pathlib.Path(R/'docs/i18n').mkdir(parents=True,exist_ok=True)
json.dump({"version":1,"source_commit":None,"target_language":"en","dictionary_file":"src/i18n/en.js","count":len(items),"items":items},open(R/'docs/i18n/missing_strings.json','w',encoding='utf-8'),ensure_ascii=False,indent=1)
print(len(items),'missing;',stats['occurrences'],'occurrences scanned;',len(have),'already translated')
print(sorted(((k,v) for k,v in stats.items() if k.startswith('by_screen')),key=lambda x:-x[1])[:12])
