#!/usr/bin/env python3
"""inbox/ → معالجة (إزالة الأخضر، قص، تحجيم للمقاس، WebP) → processed/ → deploy/public/v3-preview/assets/. لا يمس أي نظام آخر."""
import json,pathlib,sys
import cv2,numpy as np
R=pathlib.Path(__file__).resolve().parents[1];OUT=R.parents[1]/"deploy/public/v3-preview/assets"
M=json.load(open(R/"manifest.json"));by={a["file"].rsplit(".",1)[0]:a for a in M}
def key_out(bgr):
    b,g,r=[bgr[...,i].astype(np.int16) for i in range(3)]
    gd=g-np.maximum(r,b)                      # مقدار الأخضر الزائد
    a=np.clip(255-(gd-25)*255/70,0,255)       # 25..95 → شفافية متدرجة
    a=np.where(gd<25,255,a).astype(np.uint8)
    a=cv2.GaussianBlur(a,(3,3),0)
    out=bgr.copy();sp=(gd>0)&(a>0)             # إزالة انسكاب الأخضر على الحواف
    gg=np.maximum(r,b)[sp];out[...,1][sp]=np.minimum(g[sp],gg).astype(np.uint8)
    return np.dstack([out,a])
def process(src,a):
    im=cv2.imread(str(src),cv2.IMREAD_UNCHANGED)
    if im is None:return "unreadable"
    if im.ndim==3 and im.shape[2]==3 and a["alpha"]:im=key_out(im)
    if im.ndim==3 and im.shape[2]==4 and a["alpha"] and a["cat"] in("building","building_state","character","anim_sheet") and a["cat"]!="anim_sheet":
        ys,xs=np.where(im[...,3]>8)
        if len(xs):im=im[max(0,ys.min()-int(.04*im.shape[0])):ys.max()+1,xs.min():xs.max()+1]   # قص الفراغ مع ترك هامش سفلي
    th,tw=a["h"],a["w"];h,w=im.shape[:2]
    if a["cat"] in("building","building_state","character"):
        s=min(tw*.9/w,th*.94/h);nw,nh=int(w*s),int(h*s);im=cv2.resize(im,(nw,nh),interpolation=cv2.INTER_AREA if s<1 else cv2.INTER_CUBIC)
        c=np.zeros((th,tw,im.shape[2]),np.uint8);x0=(tw-nw)//2;y0=th-nh-int(th*.04);c[y0:y0+nh,x0:x0+nw]=im;im=c   # مرساة: منتصف أسفل
    elif (w,h)!=(tw,th):im=cv2.resize(im,(tw,th),interpolation=cv2.INTER_AREA if w>tw else cv2.INTER_CUBIC)
    return im
def main():
    n=0
    for f in sorted((R/"inbox").iterdir()):
        k=f.stem
        a=next((x for x in M if x["id"]==k or pathlib.Path(x["file"]).stem==k),None)
        if not a:print("؟ غير معروف:",f.name);continue
        im=process(f,a)
        if isinstance(im,str):print("✗",f.name,im);continue
        rel=pathlib.Path(a["file"]);(R/"processed"/rel.parent).mkdir(parents=True,exist_ok=True);(OUT/rel.parent).mkdir(parents=True,exist_ok=True)
        cv2.imwrite(str(R/"processed"/rel.with_suffix(".png" if a["alpha"] else ".jpg")),im)
        cv2.imwrite(str(OUT/rel.with_suffix(".webp")),im,[cv2.IMWRITE_WEBP_QUALITY,90])
        a["status"]="ready";n+=1;print("✓",a["id"])
    json.dump(M,open(R/"manifest.json","w"),ensure_ascii=False,indent=1)
    json.dump([{k:a[k] for k in("id","file","w","h","layer","z","anchor","pos","cat","status","y") if k in a} for a in M],open(OUT.parent/"manifest.public.json","w"),ensure_ascii=False)
    print(n,"imported")
main()
