import batch5_model as m, json, sys
g=float(sys.argv[1]);k=sys.argv[2]
def t(base,L): return base*1.12**L if L<=12 else base*1.12**12*g**(L-12)
r=m.run(tfn=t,label=f'g{g}',whale_share=.01 if k=='w' else 0);json.dump(r,open(f'batch5_g{g}_{k}.json','w'),indent=1)
v=r['res']['180'] if '180' in r['res'] else r['res'][180]
print(g,k,{d:(x['hq']['med'],x['by']['free_active']['hq']['med'],x['by']['paid']['hq']['med'],x['by'].get('whale',{}).get('hq',{}).get('med'),x['rev_sar_per_paid'],x['speed_min_per_paid']) for d,x in r['res'].items()})
