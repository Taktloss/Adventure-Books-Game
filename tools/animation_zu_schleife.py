"""GIF -> nahtlose Tinten-Schleife: Atlas (Graustufen = Deckkraft, 5 Spalten, 640x360) + Standbild 880x620.
Aufruf: python3 animation_zu_schleife.py <gif> <name> <zielordner> <vorschauordner> [--vignette]
--vignette: fuer Bilder, deren gemalter Rand angeschnitten ist; franst die Kanten selbst aus."""
import sys,json,numpy as np
from PIL import Image,ImageFilter
src,name,out,prev=sys.argv[1:5]; VIGNETTE="--vignette" in sys.argv
im=Image.open(src); F=[]
for i in range(im.n_frames): im.seek(i); F.append(im.convert("RGB"))
G=[np.asarray(f.convert("L").filter(ImageFilter.GaussianBlur(1.5)),np.float32) for f in F]
W,H=F[0].size
def warp(img,p):
    s,dx,dy=p; cx,cy=W/2,H/2
    return img.transform((W,H),Image.AFFINE,(s,0,cx-s*cx+dx,0,s,cy-s*cy+dy),Image.BICUBIC,fillcolor=None)
def fit(i,p):
    g=Image.fromarray(G[i]); ref=G[0][20:-20:2,30:-30:2]
    e=lambda q:abs(np.asarray(warp(g,q))[20:-20:2,30:-30:2]-ref).mean()
    best=e(p)
    for st in ((.004,1,1),(.002,.5,.5),(.0007,.2,.2)):
        go=True
        while go:
            go=False
            for k in range(3):
                for sg in (1,-1):
                    q=list(p); q[k]+=sg*st[k]; v=e(q)
                    if v<best-1e-4: best,p,go=v,q,True
    return p,best
P=[[1,0,0]]
for i in range(1,len(F)): P.append(fit(i,list(P[-1]))[0])
print(name,"letzte Transformation",[round(x,4) for x in P[-1]])
if abs(P[-1][0]-1)<.004 and max(map(abs,P[-1][1:]))<1: P=[[1,0,0]]*len(F)
# Rand beim Verkleinern: Papier aus Bild 0 auffuellen
A=[]
for f,p in zip(F,P):
    w=np.asarray(warp(f,p),np.float32); m=np.asarray(warp(Image.new("L",(W,H),255),p),np.float32)[...,None]/255
    A.append(w*m+np.asarray(F[0],np.float32)*(1-m))
O=8; N=len(A)-O
L=[A[N+i]*(1-(i+.5)/O)+A[i]*((i+.5)/O) if i<O else A[i] for i in range(N)]
ink=np.array([38,24,14.])
b=np.mean(L,0); k=9; q=[np.median(x.reshape(-1,3),0) for x in (b[:k,:k],b[:k,-k:],b[-k:,:k],b[-k:,-k:])]
if VIGNETTE:
    r=np.concatenate([b[-6:].reshape(-1,3),b[:6].reshape(-1,3)]); r=r[r.mean(1)>=np.percentile(r.mean(1),60)]; q=[np.median(r,0)]*4
y=np.linspace(0,1,H)[:,None,None]; x=np.linspace(0,1,W)[None,:,None]
bg=(q[0]*(1-x)+q[1]*x)*(1-y)+(q[2]*(1-x)+q[3]*x)*y
X=np.minimum(np.arange(W),W-1-np.arange(W))[None,:]; Y=np.minimum(np.arange(H),H-1-np.arange(H))[:,None]
E=np.clip(np.minimum(X,Y)/7,0,1)
if VIGNETTE:
    rng=np.random.default_rng(3); n=sum(np.asarray(Image.fromarray(rng.random((H//z+2,W//z+2)).astype(np.float32)).resize((W,H),Image.BICUBIC))*g for z,g in ((28,.5),(9,.3),(3,.2)))-.5
    u=np.abs((np.arange(W)+.5)/W*2-1)[None,:]; v=np.abs((np.arange(H)+.5)/H*2-1)[:,None]
    px=np.maximum(u-(1-.16),0)/.16; py=np.maximum(v-(1-.22),0)/.22
    d=1-np.sqrt(px**2+py**2)          # 1 innen, 0 am Rand, Ecken rund
    E*=np.clip((d-.10+n*.38)/.10,0,1)
al=[(np.clip((((bg-a)/(bg-ink)).mean(2)-.06)/.92,0,1)*E*255).round().astype("uint8") for a in L]
C=5; R=-(-N//C); at=Image.new("L",(W*C,H*R))
for i,a in enumerate(al): at.paste(Image.fromarray(a),(W*(i%C),H*(i//C)))
at.save(f"{out}/{name}_loop.png",optimize=True)
s=Image.fromarray(al[0]).resize((880,495),Image.LANCZOS); m=Image.new("L",(880,620)); m.paste(s,(0,62))
st=Image.new("RGBA",(880,620),(38,24,14,0)); st.putalpha(m); st.save(f"{out}/{name}.png")
json.dump({"frames":N,"columns":C,"rows":R,"fps":10,"frame_size":[W,H]},open(f"{out}/{name}_loop.json","w"))
pv=[Image.composite(Image.new("RGB",(W,H),(38,24,14)),Image.new("RGB",(W,H),(232,216,184)),Image.fromarray(a)) for a in al]
pv[0].save(f"{prev}/{name}.gif",save_all=True,append_images=pv[1:],duration=100,loop=0)
d=[abs(al[(i+1)%N].astype(float)-al[i]).mean() for i in range(N)]
print(name,N,"Schritt mittel %.2f, max %.2f, Schleifenpunkt %.2f"%(np.mean(d),max(d),d[-1]))
