"""Renders the Alkan 2 emotion sheet using the same mood values as AlkanRigMotion."""
import sys, skia
import design as d

POSES = {
 'idle':         d.Pose(mouth=.46, smile=.55),
 'greeting':     d.Pose(mouth=.88, smile=1, browL=.55, browR=.55, arm=-1.0, tilt=-.04, earL=-.12, earR=.12),
 'happy':        d.Pose(mouth=.94, smile=1, browL=.5, browR=.5, arm=-.66, armL=-.66, bounce=6, glow=.5, blush=.5),
 'celebrating':  d.Pose(mouth=1.0, smile=1, browL=.9, browR=.9, arm=-1.9, armL=-1.9, bounce=14, glow=1, squash=.5, blush=.6),
 'thinking':     d.Pose(mouth=.11, smile=.1, tilt=.07, gazeX=-.75, gazeY=-.85, browL=.75, browR=.1, browTiltR=.35, armL=-.1),
 'listening':    d.Pose(mouth=.22, smile=.4, tilt=-.075, lean=6, browL=.35, browR=.35, earL=-.2, earR=.2),
 'responding':   d.Pose(mouth=.6, smile=.6, arm=-.7, browL=.3, browR=.3),
 'sleepy':       d.Pose(mouth=.02, smile=.3, blinkL=1, blinkR=1, nod=6, tilt=.045, blush=.55, earL=.35, earR=-.35),
 'concerned':    d.Pose(mouth=.11, smile=-.85, browL=.55, browR=.55, browTiltL=-.8, browTiltR=-.8, sweat=.35, gazeX=-.4, gazeY=.45, earL=.2, earR=-.2),
 'budgetWarning':d.Pose(mouth=.77, smile=-.7, browL=.9, browR=.9, browTiltL=-1, browTiltR=-1, sweat=.5, gazeX=.65, gazeY=.05, arm=-.31),
 'sad':          d.Pose(mouth=.11, smile=-.9, browL=-.15, browR=-.15, browTiltL=-.9, browTiltR=-.9, nod=5, gazeY=.75, earL=.35, earR=-.35, blush=.25),
 'error':        d.Pose(mouth=.28, smile=-.7, browL=.5, browR=.5, browTiltL=-.9, browTiltR=-.9, sweat=.5, gazeY=.35),
}
names = list(POSES); cols = 4; rows = (len(names)+cols-1)//cols; T = 360
sheet = skia.Surface(T*cols, T*rows); cv = sheet.getCanvas(); cv.clear(d.C('#F6F2EA'))
lab = skia.Paint(AntiAlias=True, Color=d.C('#625C70'))
font = skia.Font(skia.Typeface('sans-serif'), 15)
for i, n in enumerate(names):
    img = d.render(POSES[n], bg='#F6F2EA')
    cv.save(); cv.translate((i%cols)*T, (i//cols)*T); cv.scale(T/d.W, T/d.H); cv.drawImage(img, 0, 0); cv.restore()
    cv.drawString(n, (i%cols)*T+10, (i//cols)*T+20, font, lab)
sheet.makeImageSnapshot().save(sys.argv[1])
print('ok', len(names))
