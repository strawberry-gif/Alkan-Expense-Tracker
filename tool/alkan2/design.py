"""Alkan 2 — vector mascot design preview (Skia).

The same shapes and numbers are used by lib/alkan/v2/alkan_v2_painter.dart, so what you
see in the preview PNG is what Flutter draws. Coordinates: 600 x 720 canvas, ground at y=655.
"""
import math, skia

W, H = 720, 720
def C(h, a=1.0):
    h = h.lstrip('#'); r, g, b = int(h[0:2],16), int(h[2:4],16), int(h[4:6],16)
    return skia.ColorSetARGB(int(a*255), r, g, b)

def radial(cx, cy, r, stops):
    return skia.GradientShader.MakeRadial((cx, cy), r, [C(c, a) for c, a, _ in stops], [p for _, _, p in stops])
def linear(x0, y0, x1, y1, stops):
    return skia.GradientShader.MakeLinear([(x0, y0), (x1, y1)], [C(c, a) for c, a, _ in stops], [p for _, _, p in stops])

def fill(shader=None, color=None, aa=True):
    p = skia.Paint(AntiAlias=aa)
    if shader is not None: p.setShader(shader)
    else: p.setColor(color)
    return p
def stroke(color, w, cap=skia.Paint.kRound_Cap):
    p = skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=w, Color=color)
    p.setStrokeCap(cap); p.setStrokeJoin(skia.Paint.kRound_Join); return p

INK   = '#33206B'   # outline / brows / nostrils
class Pose:
    def __init__(s, **k):
        d = dict(breath=0, lean=0, nod=0, tilt=0, gazeX=0, gazeY=0, blinkL=0, blinkR=0,
                 browL=0, browR=0, browTiltL=0, browTiltR=0, earL=0, earR=0,
                 arm=0.0, armL=0.0, mouth=0.35, smile=0.6, glow=0, bounce=0, squash=0, sweat=-1, blush=0.35)
        d.update(k); s.__dict__.update(d)

def oval(c, cx, cy, rx, ry, paint): c.drawOval(skia.Rect(cx-rx, cy-ry, cx+rx, cy+ry), paint)

def body_shader(cx=250, cy=330):
    return radial(cx, cy, 380, [('#B79AF5',1,0.0), ('#8B5FD9',1,0.45), ('#6A3FBF',1,0.8), ('#522C9C',1,1.0)])

def draw(c, p):
    # whole-figure transforms: bounce + squash around the ground
    c.save()
    c.translate(60, 0)   # figure is centred at x=360 on the 720-wide canvas
    sy = 1 + 0.011*p.breath - 0.03*p.squash
    c.translate(300, 655); c.scale(1/ sy**0.0 * (1 + (1-sy)*0.5), sy); c.translate(-300, -655-0)
    c.translate(0, -p.bounce)

    # --- ground shadow
    sh = fill(radial(300, 655, 190, [('#000000',0.22,0.0), ('#000000',0.0,1.0)]))
    c.save(); c.translate(300, 655); c.scale(1, 0.12); c.translate(-300, -655)
    oval(c, 300, 655, 190, 190, sh); c.restore()

    # --- legs
    for lx in (232, 368):
        leg = fill(linear(lx-45, 560, lx+45, 650, [('#7B4CCB',1,0), ('#52299B',1,1)]))
        c.drawRoundRect(skia.Rect(lx-44, 545, lx+44, 648), 44, 44, leg)
        c.drawRoundRect(skia.Rect(lx-44, 545, lx+44, 648), 44, 44, stroke(C(INK,0.55), 4))
        # toes highlight
        oval(c, lx, 630, 30, 9, fill(color=C('#FFFFFF',0.10)))

    # --- ears (behind head)
    def ear(side, ang):
        c.save(); sx = 1 if side > 0 else -1
        bx, by = 300 + sx*128, 130
        c.translate(bx, by); c.rotate(math.degrees(ang)); c.translate(-bx, -by)
        path = skia.Path(); 
        path.moveTo(bx - sx*58, by + 78)
        path.cubicTo(bx - sx*40, by - 20, bx + sx*18, by - 66, bx + sx*52, by - 56)
        path.cubicTo(bx + sx*92, by - 44, bx + sx*92, by + 58, bx + sx*60, by + 118)
        path.close()
        c.drawPath(path, fill(radial(bx, by, 120, [('#A27DEB',1,0), ('#6A3FBF',1,1)])))
        c.drawPath(path, stroke(C(INK,0.55), 4.5))
        inner = skia.Path()
        inner.moveTo(bx - sx*30, by + 70)
        inner.cubicTo(bx - sx*16, by - 6, bx + sx*14, by - 34, bx + sx*38, by - 26)
        inner.cubicTo(bx + sx*62, by - 14, bx + sx*60, by + 44, bx + sx*38, by + 84)
        inner.close()
        c.drawPath(inner, fill(linear(bx, by-40, bx+sx*30, by+80, [('#F6A8D0',0.95,0), ('#C27BC8',0.95,1)])))
        c.restore()
    ear(-1, p.earL); ear(+1, -p.earR if False else p.earR)

    # --- body
    body = skia.Path()
    body.moveTo(300, 280)
    body.cubicTo(500, 280, 520, 470, 478, 560)
    body.cubicTo(450, 625, 150, 625, 122, 560)
    body.cubicTo(80, 470, 100, 280, 300, 280)
    body.close()
    c.drawPath(body, fill(body_shader()))
    c.drawPath(body, stroke(C(INK,0.55), 5))
    # rim light (soft, top-left)
    c.save(); c.clipPath(body, skia.ClipOp.kIntersect, True)
    oval(c, 190, 400, 70, 190, fill(radial(190, 400, 190, [('#FFFFFF',0.22,0), ('#FFFFFF',0,1)])))
    oval(c, 470, 500, 60, 150, fill(radial(470, 500, 150, [('#2A0F66',0.30,0), ('#2A0F66',0,1)])))
    c.restore()

    # --- belly patch + vault + coin
    c.save(); c.translate(0, 30)
    oval(c, 300, 450, 140, 128, fill(linear(300, 322, 300, 578, [('#FFF4D8',1,0), ('#F3D9A2',1,1)])))
    oval(c, 300, 450, 140, 128, stroke(C('#C79A4A',0.45), 3))
    vault = skia.Path(); vault.addOval(skia.Rect(205, 372, 395, 520))
    c.drawPath(vault, fill(radial(300, 430, 120, [('#1E2750',1,0), ('#0B1024',1,1)])))
    c.drawPath(vault, stroke(C('#5B33AA'), 7))
    # lid (opened, lower right)
    lid = skia.Path(); lid.moveTo(215, 478); lid.cubicTo(250, 535, 350, 540, 392, 488); lid.cubicTo(360, 520, 250, 515, 215, 478)
    c.drawPath(lid, fill(linear(220, 480, 390, 530, [('#7C52CF',1,0), ('#4F2A98',1,1)])))
    # glow + coin
    if p.glow > 0.02:
        oval(c, 300, 446, 92, 92, fill(radial(300, 446, 92, [('#FFD84D',0.55*p.glow,0), ('#FFD84D',0,1)])))
    oval(c, 300, 446, 80, 80, fill(radial(300, 446, 80, [('#FFE680',0.35,0), ('#FFD84D',0,1)])))
    cn = fill(radial(285, 432, 52, [('#FFF1A8',1,0), ('#FFD84D',1,0.55), ('#E3A524',1,1)]))
    oval(c, 300, 446, 40, 40, cn); oval(c, 300, 446, 40, 40, stroke(C('#B9801C'), 3.5))
    oval(c, 300, 446, 28, 28, stroke(C('#B9801C',0.6), 2.5))
    c.drawRoundRect(skia.Rect(296, 432, 304, 460), 4, 4, fill(color=C('#B9801C',0.55)))
    oval(c, 286, 430, 9, 6, fill(color=C('#FFFFFF',0.75)))
    c.restore()

    # --- arms (in front of body, behind head)
    def arm(side, ang):
        sx = 1 if side > 0 else -1
        px, py = 300 + sx*160, 398           # shoulder
        c.save(); c.translate(px, py); c.rotate(math.degrees(ang) * sx)
        c.rotate(-sx*16)                      # hangs down, slightly outward at rest
        path = skia.Path()
        path.moveTo(-30, -4); path.cubicTo(-34, 40, -28, 84, -22, 108)
        path.lineTo(22, 108); path.cubicTo(28, 84, 34, 40, 30, -4)
        path.cubicTo(30, -22, -30, -22, -30, -4); path.close()
        c.drawPath(path, fill(linear(-30, 0, 30, 110, [('#A07BE8',1,0), ('#5F36B2',1,1)])))
        c.drawPath(path, stroke(C(INK,0.55), 4.5))
        oval(c, 0, 118, 36, 33, fill(radial(-8, 104, 48, [('#B096F2',1,0), ('#6A3FBF',1,1)])))
        oval(c, 0, 118, 36, 33, stroke(C(INK,0.55), 4.5))
        oval(c, -sx*30, 112, 13, 16, fill(radial(-sx*30, 108, 18, [('#A07BE8',1,0), ('#6A3FBF',1,1)])))   # thumb
        oval(c, -sx*30, 112, 13, 16, stroke(C(INK,0.55), 4))
        oval(c, -10, 106, 11, 6, fill(color=C('#FFFFFF',0.30)))
        c.restore()
    arm(-1, p.armL); arm(+1, p.arm)

    # --- neck shadow onto body
    oval(c, 300, 384, 178, 28, fill(radial(300, 384, 178, [('#1B0A4A',0.40,0), ('#1B0A4A',0,1)])))

    # --- HEAD group
    c.save(); c.translate(300, 380); c.rotate(math.degrees(p.tilt)); c.translate(-300, -380); c.translate(p.lean, p.nod - 26)
    head = skia.Path(); head.addOval(skia.Rect(95, 95, 505, 425))
    hs = radial(235, 190, 360, [('#B99CF7',1,0.0), ('#8B5FD9',1,0.5), ('#6B40C0',1,0.85), ('#552F9F',1,1.0)])
    c.drawPath(head, fill(hs)); c.drawPath(head, stroke(C(INK,0.55), 5))
    def head_overlays():
        oval(c, 215, 150, 120, 46, fill(radial(215, 150, 120, [('#FFFFFF',0.30,0), ('#FFFFFF',0,1)])))
        oval(c, 470, 330, 70, 120, fill(radial(470, 330, 120, [('#2A0F66',0.26,0), ('#2A0F66',0,1)])))
    c.save(); c.clipPath(head, skia.ClipOp.kIntersect, True)
    head_overlays()
    c.restore()

    # cheeks
    for cx in (148, 452):
        oval(c, cx, 322, 40, 26, fill(radial(cx, 322, 42, [('#FF8FB6', p.blush, 0), ('#FF8FB6', 0, 1)])))

    # eyes
    def eye(cx, blink, side):
        ex, ey, rx, ry = cx, 240, 50, 58
        e = skia.Path(); e.addOval(skia.Rect(ex-rx, ey-ry, ex+rx, ey+ry))
        c.drawPath(e, fill(radial(ex, ey-20, 80, [('#FFFFFF',1,0.55), ('#E7E1F5',1,1)])))
        c.save(); c.clipPath(e, skia.ClipOp.kIntersect, True)
        gx, gy = p.gazeX*rx*0.34, p.gazeY*ry*0.30
        ix, iy = ex+gx, ey+gy+4
        oval(c, ix, iy, 31, 34, fill(radial(ix-6, iy-8, 40, [('#5A3AA0',1,0), ('#2A1858',1,0.7), ('#160B33',1,1)])))
        oval(c, ix+1, iy+2, 17, 19, fill(color=C('#0D0620')))
        oval(c, ix-10, iy-12, 9, 9, fill(color=C('#FFFFFF')))
        oval(c, ix+10, iy+11, 4.5, 4.5, fill(color=C('#FFFFFF',0.9)))
        # soft lid shadow
        oval(c, ex, ey-ry+4, rx+4, 20, fill(radial(ex, ey-ry+4, 60, [('#4B2A8F',0.20,0), ('#4B2A8F',0,1)])))
        c.restore()
        c.drawPath(e, stroke(C(INK), 4.5))
        if blink > 0.01:
            cover = ey - ry - 10 + blink*(2*ry+22)
            ex_clip = skia.Path(); ex_clip.addOval(skia.Rect(ex-rx-7, ey-ry-7, ex+rx+7, ey+ry+7))
            c.save(); c.clipPath(ex_clip, skia.ClipOp.kIntersect, True); c.clipRect(skia.Rect(ex-rx-12, ey-ry-14, ex+rx+12, cover))
            c.drawRect(skia.Rect(ex-rx-12, ey-ry-14, ex+rx+12, cover), fill(hs))
            head_overlays(); c.restore()
            if blink > 0.2:
                ly = min(cover, ey + 10)
                lp = skia.Path(); lp.moveTo(ex-rx*0.82, ly-2); lp.quadTo(ex, ly+16, ex+rx*0.82, ly-2)
                c.drawPath(lp, stroke(C(INK), 6))
    eye(228, p.blinkL, -1); eye(372, p.blinkR, +1)

    # snout
    oval(c, 300, 312, 66, 46, fill(linear(300, 270, 300, 360, [('#CDB2FA',1,0), ('#A07BE8',1,1)])))
    oval(c, 300, 312, 66, 46, stroke(C(INK,0.6), 4.5))
    oval(c, 282, 296, 24, 9, fill(color=C('#FFFFFF',0.35)))
    for nx in (278, 322): oval(c, nx, 316, 8.5, 12, fill(color=C(INK)))

    # mouth (smile -1..1, open 0..1.2)
    mo, sm = max(0.0, min(1.25, p.mouth)), max(-1.0, min(1.0, p.smile))
    x0, y0 = 300, 372
    w = 50 + 8*mo
    cornerY = y0 - sm*13
    if mo < 0.12:
        mp = skia.Path(); mp.moveTo(x0-w, cornerY); mp.quadTo(x0, y0 + sm*16 + 6, x0+w, cornerY)
        c.drawPath(mp, stroke(C(INK), 6))
    else:
        depth = 16 + mo*46
        mp = skia.Path(); mp.moveTo(x0-w, cornerY)
        mp.quadTo(x0, y0 - 2 + sm*6 - 8, x0+w, cornerY)
        mp.cubicTo(x0+w*0.8, y0 + depth + sm*8, x0-w*0.8, y0 + depth + sm*8, x0-w, cornerY)
        mp.close()
        c.drawPath(mp, fill(linear(x0, y0, x0, y0+depth, [('#3A1250',1,0), ('#220A33',1,1)])))
        c.save(); c.clipPath(mp, skia.ClipOp.kIntersect, True)
        oval(c, x0, y0 + depth + 4, w*0.6, depth*0.55, fill(linear(x0, y0+depth*0.4, x0, y0+depth+10, [('#FF8EA2',1,0), ('#F0607F',1,1)])))
        c.restore()
        c.drawPath(mp, stroke(C(INK), 5))

    # brows
    def brow(cx, raise_, tilt, side):
        c.save(); by = 160 - raise_*14
        c.translate(cx, by); c.rotate(math.degrees(tilt*0.35)*side)
        bp = skia.Path(); bp.moveTo(-36, 6); bp.quadTo(0, -12, 36, 4)
        c.drawPath(bp, stroke(C(INK), 13)); c.restore()
    brow(228, p.browL, p.browTiltL, +1); brow(372, p.browR, p.browTiltR, -1)

    # sweat drop
    if p.sweat >= 0:
        t = max(0.0, min(1.0, p.sweat)); a = math.sin(t*math.pi)
        sx, sy2 = 120, 235 + t*40
        dp = skia.Path(); dp.moveTo(sx, sy2-30); dp.cubicTo(sx+26, sy2+2, sx+22, sy2+34, sx, sy2+34); dp.cubicTo(sx-22, sy2+34, sx-26, sy2+2, sx, sy2-30)
        c.drawPath(dp, fill(linear(sx-20, sy2-20, sx+20, sy2+34, [('#BFEFFF',a,0), ('#4CB8F0',a,1)])))
        c.drawPath(dp, stroke(C('#2678B8',a), 3))
        oval(c, sx-8, sy2+2, 5, 9, fill(color=C('#FFFFFF',0.8*a)))
    c.restore()   # head
    c.restore()   # figure

def render(p, size=(W, H), bg='#F6F2EA'):
    s = skia.Surface(size[0], size[1]); cv = s.getCanvas(); cv.clear(C(bg)); draw(cv, p)
    return s.makeImageSnapshot()

if __name__ == '__main__':
    import sys
    poses = {
      'idle': Pose(),
      'happy': Pose(mouth=0.9, smile=1, browL=.5, browR=.5, arm=-1.0, bounce=6, glow=.6),
      'concerned': Pose(mouth=0.05, smile=-0.9, browL=.5, browR=.5, browTiltL=-.9, browTiltR=-.9, sweat=.4, gazeX=-.4, gazeY=.4),
      'thinking': Pose(mouth=0.1, smile=0.1, tilt=.07, gazeX=-.7, gazeY=-.8, browL=.7, browR=.0, browTiltR=.4),
      'sleepy': Pose(mouth=0.08, smile=0.3, blinkL=1, blinkR=1, nod=8, tilt=.05, blush=.5),
      'celebrate': Pose(mouth=1.1, smile=1, browL=.9, browR=.9, arm=-2.3, armL=-2.3, bounce=14, glow=1, squash=.5),
      'talk': Pose(mouth=0.8, smile=.5, arm=-.6, browL=.3, browR=.3),
      'wink': Pose(mouth=0.5, smile=1, blinkL=1, arm=-.5),
    }
    names = list(poses); cols = 4; rows = (len(names)+cols-1)//cols
    sheet = skia.Surface(W*cols//2, H*rows//2); cv = sheet.getCanvas(); cv.clear(C('#F6F2EA'))
    for i, n in enumerate(names):
        img = render(poses[n]); cv.save(); cv.translate((i%cols)*W//2, (i//cols)*H//2); cv.scale(.5,.5); cv.drawImage(img, 0, 0); cv.restore()
    sheet.makeImageSnapshot().save(sys.argv[1] if len(sys.argv)>1 else '/tmp/alkan2_sheet.png')
    print(names)
