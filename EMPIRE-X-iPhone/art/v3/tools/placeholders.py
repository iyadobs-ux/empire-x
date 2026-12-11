#!/usr/bin/env python3
"""يولّد صور تجريبية مؤقتة (مخطط/تسمية) في inbox_test/ لاختبار خط الأنابيب فقط — لا تُعتمد كفن."""
import json,pathlib,sys,cv2,numpy as np
R=pathlib.Path(__file__).resolve().parents[1];M=json.load(open(R/"manifest.json"));only=sys.argv[1:]
d=R/"_placeholders";d.mkdir(exist_ok=True)
for a in M:
    if only and not any(a["id"].startswith(o) for o in only):continue
    w,h=a["w"],a["h"];im=np.zeros((h,w,3),np.uint8);im[:]=(0,255,0)
    if a["cat"] in("building","building_state"):
        t=int(a["id"].split("_t")[-1]) if "_t" in a["id"] else 0;bw,bh=int(w*.6),int(h*(.45+.08*t))
        cv2.rectangle(im,((w-bw)//2,h-bh-20),((w+bw)//2,h-20),(120+t*25,150,210-t*20),-1);cv2.putText(im,a["id"],(w//2-bw//2+10,h-bh//2),cv2.FONT_HERSHEY_SIMPLEX,max(.5,w/1500),(255,255,255),2)
    else:cv2.rectangle(im,(4,4),(w-5,h-5),(60,60,60),3);cv2.putText(im,a["id"],(20,h//2),cv2.FONT_HERSHEY_SIMPLEX,max(.5,w/1500),(255,255,255),2)
    cv2.imwrite(str(d/(pathlib.Path(a["file"]).stem+".png")),im)
print("done",d)
