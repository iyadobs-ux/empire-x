import json,pathlib
from PIL import Image,ImageDraw,ImageFont
root=pathlib.Path(__file__).resolve().parent.parent;out=root/'deploy'/'public'
B=json.load(open(root/'brand'/'brand.json',encoding='utf-8'))
def lerp(a,b,t):return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))
def mark(size,pad=.0,bg=True):
    S=size*4;im=Image.new('RGBA',(S,S),(0,0,0,0));d=ImageDraw.Draw(im)
    if bg:d.rectangle([0,0,S,S],fill='#0a1424')
    m=S*(.5-.5*(1-pad));
    def P(x,y):return (S*pad/2+x/120*S*(1-pad), S*pad/2+y/120*S*(1-pad))
    hexa=[P(60,6),P(106,30),P(106,90),P(60,114),P(14,90),P(14,30)]
    d.polygon(hexa,fill='#0a1424');d.line(hexa+[hexa[0],hexa[1]],fill='#f5b73a',width=max(2,int(S*.035)),joint='curve')
    w=int(S*(1-pad)*13/120)
    d.line([P(84,36),P(36,84)],fill='#ffffff',width=w);
    for c in (P(84,36),P(36,84)):d.ellipse([c[0]-w/2,c[1]-w/2,c[0]+w/2,c[1]+w/2],fill='#ffffff')
    d.line([P(36,36),P(84,84)],fill='#0a1424',width=int(w*1.45))
    # gold gradient X bar
    bar=Image.new('RGBA',(S,S),(0,0,0,0));bd=ImageDraw.Draw(bar);bd.line([P(36,36),P(84,84)],fill='#ffffff',width=w)
    for c in (P(36,36),P(84,84)):bd.ellipse([c[0]-w/2,c[1]-w/2,c[0]+w/2,c[1]+w/2],fill='#ffffff')
    g=Image.new('RGBA',(S,S));gd=ImageDraw.Draw(g)
    for y in range(S):gd.line([(0,y),(S,y)],fill=lerp((255,233,160),(181,120,15),y/S)+(255,))
    im.paste(g,(0,0),bar.split()[3])
    st=[P(60,15),P(63,21),P(69,24),P(63,27),P(60,33),P(57,27),P(51,24),P(57,21)]
    d.polygon(st,fill='#f5b73a')
    return im.resize((size,size),Image.LANCZOS)
for n,pad in((192,.18),(512,.18),(180,.14)):
    mark(n,pad).convert('RGB').save(out/('icon-%d.png'%n if n!=180 else 'apple-touch-icon.png'))
mark(32,.04).convert('RGB').save(out/'favicon.png')
# OG image
W,H=1200,630;im=Image.new('RGB',(W,H),'#0a1424');d=ImageDraw.Draw(im)
for y in range(H):d.line([(0,y),(W,y)],fill=lerp((22,40,74),(6,13,25),y/H))
lg=mark(300,.02,bg=False);im.paste(lg,(110,165),lg)
def font(sz,bold=True):
    for f in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
        try:return ImageFont.truetype(f,sz)
        except Exception:pass
    return ImageFont.load_default()
d.text((470,200),'EMPIRE',font=font(96),fill='#ffffff');d.text((470+d.textlength('EMPIRE ',font=font(96)),190),'X',font=font(116),fill='#f5b73a')
d.text((472,330),B['tagEn'],font=font(34),fill='#f5b73a')
im.save(out/'og-image.png');print('assets ok')
