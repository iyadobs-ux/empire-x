import batch5_model as m, json, sys
def D(base,L):
    x=base*1.12**L if L<=12 else base*1.12**12*3.0**(L-12);return min(x,172800)
k,seed=sys.argv[1],int(sys.argv[2])
r=m.run(tfn=D if k=='D' else m.t_cur,seed=seed,whale_share=.01,snap=(180,));v=r['res'][180];b=v['by']
json.dump(dict(k=k,seed=seed,hq=v['hq'],low=b['free_low']['hq'],act=b['free_active']['hq'],paid=b['paid']['hq'],whale=b['whale']['hq'],rev=v['rev_sar_per_paid'],spd=v['speed_min_per_paid'],gold=v['gold']['med'],wood=v['wood']['med'],stone=v['stone']['med'],lowdef=b['free_low']['defeats']),open(f'batch5_seed_{k}_{seed}.json','w'))
