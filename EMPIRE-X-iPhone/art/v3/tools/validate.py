#!/usr/bin/env python3
"""تقرير جاهزية الأصول: المفقود/الجاهز، المقاسات، وجود قناة ألفا."""
import json,pathlib,cv2
R=pathlib.Path(__file__).resolve().parents[1];M=json.load(open(R/"manifest.json"));bad=0;ok=0;miss=[]
for a in M:
    p=R/"processed"/pathlib.Path(a["file"]).with_suffix(".png" if a["alpha"] else ".jpg")
    if not p.exists():miss.append(a["id"]);continue
    im=cv2.imread(str(p),cv2.IMREAD_UNCHANGED);h,w=im.shape[:2]
    if (w,h)!=(a["w"],a["h"]):print("✗ مقاس",a["id"],(w,h),"المطلوب",(a["w"],a["h"]));bad+=1
    elif a["alpha"] and (im.ndim<3 or im.shape[2]!=4):print("✗ بلا ألفا",a["id"]);bad+=1
    else:ok+=1
print(f"جاهز {ok}/{len(M)} · أخطاء {bad} · مفقود {len(miss)}")
cats={}
for a in M:cats.setdefault(a["cat"],[0,0])[0]+=1
for i in miss:
    c=next(a["cat"] for a in M if a["id"]==i);cats[c][1]+=1
for c,(t,m) in cats.items():print(f"  {c}: مفقود {m}/{t}")
