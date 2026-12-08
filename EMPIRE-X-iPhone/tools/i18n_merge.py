import json,re,pathlib,sys
new=json.load(open(sys.argv[1],encoding='utf-8')); label=sys.argv[2]
AR=re.compile('[؀-ۿ]')
p=pathlib.Path('src/i18n/en.js');t=p.read_text(encoding='utf-8')
have=set(re.findall(r'^"((?:[^"\\]|\\.)*)":',t,flags=re.M))
add={k:v for k,v in new.items() if k!='العربية' and not AR.search(v) and k.count('#')==v.count('#') and json.dumps(k,ensure_ascii=False)[1:-1] not in have}
i=t.rindex('};');body=t[:i].rstrip()
if not body.endswith(','): body+=','
p.write_text(body+'\n/* ---- '+label+' ---- */\n'+',\n'.join(json.dumps(k,ensure_ascii=False)+':'+json.dumps(v,ensure_ascii=False) for k,v in sorted(add.items()))+'\n'+t[i:],encoding='utf-8')
print('added',len(add),'of',len(new))
