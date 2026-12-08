from PIL import Image, ImageDraw
import numpy as np, glob, json, sys
from scipy import ndimage as ndi

def eyes(path):
    im=np.asarray(Image.open(path).convert('RGBA')).astype(int)
    a=im[...,3]>40
    ys,xs=np.where(a)
    x0,y0,x1,y1=xs.min(),ys.min(),xs.max(),ys.max()
    H=y1-y0
    # sclera: near-white, slightly cool; exclude cream belly (R>>B)
    r,g,b=im[...,0],im[...,1],im[...,2]
    white=(r>222)&(g>222)&(b>222)&(abs(r-b)<26)&a
    white[:y0]=False; white[y0+int(H*.55):]=False
    # close small gaps (highlight dots / outline breaks)
    white=ndi.binary_closing(white,iterations=2)
    filled=ndi.binary_fill_holes(white)
    lab,n=ndi.label(filled)
    out=[]
    for i in range(1,n+1):
        ys2,xs2=np.where(lab==i)
        area=len(ys2)
        if area<500 or area>14000: continue
        w=xs2.max()-xs2.min()+1; h=ys2.max()-ys2.min()+1
        if not (0.65<w/h<1.5): continue
        if area/(w*h)<0.62: continue
        # must contain dark pixels (pupil)
        sub=im[ys2,xs2]
        dark=((sub[:,0]<80)&(sub[:,1]<80)&(sub[:,2]<110)).sum()
        if dark<40: continue
        out.append(dict(cx=float(xs2.mean()),cy=float(ys2.mean()),w=int(w),h=int(h),area=int(area)))
    return (int(x0),int(y0),int(x1),int(y1)),out
if __name__=='__main__' and False:
    res={}
    for p in sorted(glob.glob('alkan_*.webp')):
        bb,e=eyes(p); res[p]=dict(bbox=bb,eyes=e)
        print(p,bb,[(round(x['cx']),round(x['cy']),x['w'],x['h']) for x in e])
    json.dump(res,open('/tmp/blink/eyes.json','w'))
