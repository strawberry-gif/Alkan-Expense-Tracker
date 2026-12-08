import sys, json, os
HERE=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,HERE)
from detect_eyes import eyes as detect_eyes
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
from scipy import ndimage as ndi

OUT=os.path.join(HERE,'out_warn'); os.makedirs(OUT,exist_ok=True)
SRC=Image.open(os.path.join(HERE,'alkan_budget_warning.png')).convert('RGBA')
a=np.asarray(SRC).astype(int)
r,g,b,al=a[...,0],a[...,1],a[...,2],a[...,3]
H,W=al.shape

# 1) remove speech bubble + its fringe
blue=(b>170)&(r<150)&(g>110)&(al>20)&(b-r>70)
lab,n=ndi.label(ndi.binary_dilation(blue,iterations=2))
sizes=ndi.sum(blue,lab,range(1,n+1))
big=np.isin(lab,[i+1 for i,s in enumerate(sizes) if s>3000])
zone=ndi.binary_dilation(big,iterations=9)
purple=(b>r+30)&(r>70)&(r<200)&(g<150)
dark=(r<90)&(g<80)&(b<120)
keep=purple|dark
bubble=zone&~keep
blue[:]=False
cyan=(b>140)&False&(b>140)&(g>b*0.6)&(g>r+30)&(r<170)&(al>20)
bubble=bubble|(ndi.binary_dilation(cyan,iterations=1)&(g>b*0.5)&(b>r+20))
clean=a.copy(); clean[bubble,3]=0
# also drop isolated specks of the zone
alpha=clean[...,3]>20
lab2,n2=ndi.label(alpha); sz=ndi.sum(alpha,lab2,range(1,n2+1))
alpha=np.isin(lab2,[i+1 for i,s in enumerate(sz) if s>2000])
clean[~alpha,3]=0
Image.fromarray(clean.astype('uint8'),'RGBA').save(os.path.join(HERE,'out_warn','clean.png'))
clean[clean[...,3]<=20,:3]=[141,86,248]
r,g,b,al=[clean[...,i] for i in range(4)]
S=clean[...,3]>20
ys,xs=np.where(S); BB=(xs.min()-10,ys.min()-10,xs.max()+11,ys.max()+11)
print('canvas bbox',BB,'size',(BB[2]-BB[0],BB[3]-BB[1]))
FACE=np.array([150,105,230],dtype='uint8')
# sample face colour near cheek
FACE=np.median(clean[300:330,460:480,:3].reshape(-1,3),axis=0).astype('uint8'); print('face',FACE)

yy,xx=np.mgrid[0:H,0:W]
base=clean.copy()
parts={}
def save(name,arr,mask,box,lossless=True,feather=0.8):
    x0,y0,x1,y1=box
    if name.startswith(('brow','ear')):
        w_=(arr[...,0]>185)&(arr[...,1]>185)&(arr[...,2]>185)&((arr[...,0]-arr[...,2])<30)
        mask=mask&~ndi.binary_dilation(w_,iterations=1)
    sub=arr[y0:y1,x0:x1,:3].astype('uint8')
    m=Image.fromarray((mask[y0:y1,x0:x1]*255).astype('uint8'))
    if feather: m=m.filter(ImageFilter.GaussianBlur(feather))
    im=Image.fromarray(sub,'RGB').convert('RGBA'); im.putalpha(m)
    im.save(f'{OUT}/{name}.webp','WEBP',lossless=lossless,quality=95,method=6)
    parts[name]=dict(x=x0-BB[0],y=y0-BB[1],w=x1-x0,h=y1-y0)

def fill_face(mask,feather=2.0):
    global base
    m=Image.fromarray((mask*255).astype('uint8')).filter(ImageFilter.GaussianBlur(feather))
    layer=Image.new('RGBA',(W,H),tuple(int(v) for v in FACE)+(255,))
    cur=Image.fromarray(base.astype('uint8'),'RGBA')
    cur.paste(layer,(0,0),m); base=np.asarray(cur).astype(int)

# 2) eyes
bb0,es=detect_eyes(os.path.join(HERE,'out_warn','clean.png'))
es=sorted(es,key=lambda e:e['cx']); print('eyes',[(round(e['cx']),round(e['cy']),e['w'],e['h']) for e in es])
if len(es)==1: es.append(dict(cx=607,cy=204,w=54,h=54,area=0)); es=sorted(es,key=lambda e:e['cx'])
assert len(es)==2
rig={'eyes':[]}
for i,e in enumerate(es):
    cx,cy,w,h=e['cx'],e['cy'],e['w'],e['h']
    rad=(w/2+6)
    d=np.sqrt(((xx-cx)/(w/2+6))**2+((yy-cy)/(h/2+6))**2)
    eye_mask=d<=1.0   # sclera + outline
    inner=np.sqrt(((xx-cx)/(w/2-3))**2+((yy-cy)/(h/2-3))**2)<=1.0
    pup=(r<95)&(g<95)&(b<125)&inner&(al>20)
    labp,np_=ndi.label(pup); 
    if np_>0:
        szs=ndi.sum(pup,labp,range(1,np_+1)); pup=labp==(1+int(np.argmax(szs)))
    pup=ndi.binary_fill_holes(ndi.binary_closing(pup,iterations=2))
    pup_d=ndi.binary_dilation(pup,iterations=1)
    py,px=np.where(pup_d); pbox=(px.min()-1,py.min()-1,px.max()+2,py.max()+2)
    # sclera sprite: eye disk with pupil area whitened
    scl=clean.copy(); wh=ndi.binary_dilation(pup,iterations=3)
    scl[wh&eye_mask,:3]=[250,250,252]
    ebox=(int(cx-w/2-8),int(cy-h/2-8),int(cx+w/2+8),int(cy+h/2+8))
    save(f'eye{i}_sclera',scl,eye_mask,ebox,feather=0.6)
    save(f'eye{i}_pupil',clean,pup_d,pbox,feather=0.6)
    rig['eyes'].append(dict(cx=cx-BB[0],cy=cy-BB[1],w=int(w),h=int(h),
        px=float((px.mean())-BB[0]),py=float((py.mean())-BB[1])))
    fill_face(d<=1.18,feather=2.0)
# lid colour
rig['face']=[int(v) for v in FACE]

# 3) brows: dark pixels inside tuft boxes
for name,(x0,y0,x1,y1) in {'brow0':(478,122,552,182),'brow1':(584,116,656,178)}.items():
    box=np.zeros((H,W),bool); box[y0:y1,x0:x1]=True
    m=dark&box&(al>20)
    # keep only comps not part of an eye outline (eye outline sits below y~170 within eye ellipses)
    for e in es:
        dd=np.sqrt(((xx-e['cx'])/(e['w']/2+9))**2+((yy-e['cy'])/(e['h']/2+9))**2)
        m&=~(dd<=1.0)
    m=ndi.binary_dilation(m,iterations=1)&(al>20)&box&~((r>175)&(g>175)&(b>175))&~((b>r+50)&(g>r+15)&(g<b*0.95)&(b>120)&(g>90))
    m=ndi.binary_fill_holes(m)
    ys_,xs_=np.where(m); 
    if len(ys_)==0: print('no brow',name); continue
    bx=(xs_.min()-2,ys_.min()-2,xs_.max()+3,ys_.max()+3)
    save(name,clean,m,bx,feather=0.6)
    rig[name]=dict(px=float(xs_.mean()-BB[0]),py=float(ys_.max()-BB[1]))
    base[m&~box|m,3]=0  # remove from base (tufts float above the head)
    # if inside head interior, fill with face colour
    inside=ndi.binary_closing(S&~m,iterations=6)&m
    fill_face(inside,feather=1.0); 

# 4) ears (protrusions): silhouette minus opened core in the head band
disk=lambda rr:(np.add.outer(np.arange(-rr,rr+1)**2,np.arange(-rr,rr+1)**2)<=rr*rr)
core=ndi.binary_opening(S,structure=disk(34))
ear_all=S&~core
for name,(x0,y0,x1,y1) in {'ear0':(400,140,500,235),'ear1':(600,140,700,235)}.items():
    box=np.zeros((H,W),bool); box[y0:y1,x0:x1]=True
    m=ear_all&box
    labm,nm=ndi.label(m)
    if nm>1:
        szs=ndi.sum(m,labm,range(1,nm+1)); m=labm==(1+int(np.argmax(szs)))
    overlap=ndi.binary_dilation(m,iterations=14)&S
    sprite_mask=m|overlap
    ys_,xs_=np.where(sprite_mask)
    bx=(xs_.min()-2,ys_.min()-2,xs_.max()+3,ys_.max()+3)
    save(name,clean,sprite_mask,bx,feather=0.5)
    # pivot = where ear meets head
    ov=ndi.binary_dilation(m,iterations=3)&core
    oy,ox=np.where(ov)
    rig[name]=dict(px=float(ox.mean()-BB[0]),py=float(oy.mean()-BB[1]))
    base[m,3]=0

# 5) mouth: non-purple pixels inside an ellipse at the mouth
mcx,mcy,mrx,mry=572,326,36,44
dm=np.sqrt(((xx-mcx)/mrx)**2+((yy-mcy)/mry)**2)<=1.0
nonpurple=~purple
mm=dm&nonpurple&(al>20)
mm=ndi.binary_closing(mm,iterations=2); mm=ndi.binary_fill_holes(mm)
labm,nm=ndi.label(mm); szs=ndi.sum(mm,labm,range(1,nm+1)); mm=labm==(1+int(np.argmax(szs)))
mm=ndi.binary_dilation(mm,iterations=2)
ys_,xs_=np.where(mm); bx=(xs_.min()-2,ys_.min()-2,xs_.max()+3,ys_.max()+3)
save('mouth',clean,mm,bx,feather=0.6)
rig['mouth']=dict(px=float(xs_.mean()-BB[0]),py=float(ys_.min()-BB[1]+4))
fill_face(ndi.binary_dilation(mm,iterations=3),feather=1.5)

# 6) pointing arm
OFF=(307,124)
poly=[(x+OFF[0],y+OFF[1]) for x,y in [(356,170),(392,96),(560,80),(560,236),(452,266),(404,270)]]
pm=Image.new('L',(W,H),0); ImageDraw.Draw(pm).polygon(poly,fill=255); pm=np.asarray(pm)>0
core_t=ndi.binary_opening(S,structure=disk(52))
arm_only=pm&S&~core_t
arm_only=ndi.binary_opening(arm_only,iterations=1)
labs,ns=ndi.label(arm_only); szs=ndi.sum(arm_only,labs,range(1,ns+1)); arm_only=labs==(1+int(np.argmax(szs)))
arm_core=arm_only|(ndi.binary_dilation(arm_only,iterations=18)&S&pm)
# base keeps overlap region: remove only the part right of seam shifted by 20px into the arm
seam=[(x+OFF[0],y+OFF[1]) for x,y in [(374,176),(404,100),(560,80),(560,236),(452,266),(424,270)]]
pm2=Image.new('L',(W,H),0); ImageDraw.Draw(pm2).polygon(seam,fill=255); pm2=np.asarray(pm2)>0
core55=ndi.binary_opening(S,structure=disk(52))
rbox=np.zeros((H,W),bool); rbox[225:430,640:W]=True
remove=ndi.binary_dilation((pm2&S)|(S&~core55&rbox),iterations=3)&S&rbox
ys_,xs_=np.where(arm_core); bx=(xs_.min()-2,ys_.min()-2,xs_.max()+3,ys_.max()+3)
save('arm',clean,arm_core,bx,feather=0.5)
rig['arm']=dict(px=699-BB[0],py=346-BB[1])
base[remove,3]=0

# 6b) sweat drop: blue drop + its dark outline on the left cheek
sb=np.zeros((H,W),bool); sb[205:290,415:480]=True
bl=(b>170)&(g>110)&(r<150)&(b-r>60)&sb&(al>20)
bl=ndi.binary_closing(bl,iterations=2)
labs,ns=ndi.label(bl); szs=ndi.sum(bl,labs,range(1,ns+1)); bl=labs==(1+int(np.argmax(szs)))
bl=ndi.binary_fill_holes(bl)
drop=ndi.binary_dilation(bl,iterations=4)&(bl|dark|((b>r+40)&(g>r)))&sb
drop=ndi.binary_fill_holes(drop)
ys_,xs_=np.where(drop); bx=(xs_.min()-2,ys_.min()-2,xs_.max()+3,ys_.max()+3)
save('sweat',clean,drop,bx,feather=0.6)
rig['sweat']=dict(px=float(xs_.mean()-BB[0]),py=float(ys_.min()-BB[1]))
fill_face(ndi.binary_dilation(drop,iterations=3),feather=1.5)

# 7) base
white_res=(base[...,0]>200)&(base[...,1]>200)&(base[...,2]>200)&((base[...,0]-base[...,2])<25)
base[white_res,3]=0
bm=base[...,3]>20
bbx=BB
Image.fromarray(base[BB[1]:BB[3],BB[0]:BB[2]].astype('uint8'),'RGBA').save(f'{OUT}/base.webp','WEBP',quality=92,method=6)
parts['base']=dict(x=0,y=0,w=BB[2]-BB[0],h=BB[3]-BB[1])
rig['canvas']=[BB[2]-BB[0],BB[3]-BB[1]]
rig['coin']=dict(cx=572-BB[0],cy=474-BB[1],r=44)
rig['neck']=dict(px=574-BB[0],py=400-BB[1])
rig['parts']=parts
json.dump(rig,open(f'{OUT}/rig.json','w'),indent=1,default=lambda o:o.item() if hasattr(o,'item') else str(o))
print({k:v for k,v in parts.items()})
