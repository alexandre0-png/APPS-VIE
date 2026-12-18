import sys
sys.path.insert(0,"/home/user/APPS-VIE/jeu-2-rodeo/blender")
from PIL import Image, ImageDraw, ImageFilter
import v8_publication_post as P
raw, out = sys.argv[1], sys.argv[2]
im = Image.open(raw).convert("RGBA"); w,h = im.size
# ciel coucher de soleil
top=(70,120,214); mid=(255,170,96); hor=(255,226,160)
bg=Image.new("RGB",im.size); px=bg.load()
for y in range(h):
    t=y/(h*0.62)
    if t>1: t=1
    if t<0.55: a,b,u=top,mid,t/0.55
    else: a,b,u=mid,hor,(t-0.55)/0.45
    c=tuple(int(a[i]+(b[i]-a[i])*u) for i in range(3))
    for x in range(w): px[x,y]=c
bg=bg.convert("RGBA")
# soleil
sun=Image.new("RGBA",im.size,(0,0,0,0)); d=ImageDraw.Draw(sun)
cx,cy,r=int(w*0.78),int(h*0.42),int(w*0.07)
d.ellipse([cx-r*3,cy-r*3,cx+r*3,cy+r*3],fill=(255,230,170,70)); sun=sun.filter(ImageFilter.GaussianBlur(w//30))
d=ImageDraw.Draw(sun); d.ellipse([cx-r,cy-r,cx+r,cy+r],fill=(255,248,220,255))
bg.alpha_composite(sun)
bg.alpha_composite(im)
# vignettage doux
v=Image.new("L",im.size,0); ImageDraw.Draw(v).ellipse([-w*0.25,-h*0.25,w*1.25,h*1.2],fill=255)
v=v.filter(ImageFilter.GaussianBlur(w//6))
dark=Image.new("RGBA",im.size,(40,20,10,110)); inv=Image.eval(v,lambda p:255-p)
bg.paste(dark,(0,0),inv)
# degrade sombre bas pour le logo
g=Image.new("RGBA",im.size,(0,0,0,0)); gd=ImageDraw.Draw(g)
for y in range(int(h*0.62)+1,h):
    a=int(150*max(0,(y-h*0.62)/(h*0.38))**1.5); gd.line([(0,y),(w,y)],fill=(30,18,10,a))
bg.alpha_composite(g)
lw=int(w*0.76); lgw,lgh=P.logo(lw).size
P.paste_logo(bg,lw,((w-lw)//2,h-lgh-int(h*0.035)))
bg.convert("RGB").resize((512,512),Image.LANCZOS).save(out)
