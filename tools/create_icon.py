from PIL import Image, ImageDraw, ImageFilter
from pathlib import Path
import json, math

N = 1024
im = Image.new("RGB", (N, N))
pix = im.load()
for y in range(N):
    for x in range(N):
        a = math.exp(-(((x-460)/420)**2+((y-390)/390)**2)*2)
        b = math.exp(-(((x-800)/340)**2+((y-760)/380)**2)*2)
        pix[x,y] = (int(7+8*a+13*b), int(13+29*a+7*b), int(28+43*a+34*b))
d = ImageDraw.Draw(im, "RGBA")
for n in range(80, 1000, 64):
    d.line([(n,0),(n,1024)], fill=(80,150,210,17), width=2)
    d.line([(0,n),(1024,n)], fill=(80,150,210,17), width=2)
for pts in [[(0,350),(125,350),(215,260),(300,260)],[(0,690),(120,690),(215,785),(315,785)],
            [(1024,335),(910,335),(820,245),(740,245)],[(1024,700),(925,700),(840,785),(770,785)]]:
    d.line(pts, fill=(54,148,196,95), width=3)
    x,y = pts[-1]
    d.ellipse((x-5,y-5,x+5,y+5), fill=(75,203,234,180))
ring = [(330,170),(694,170),(850,326),(850,698),(694,854),(330,854),(174,698),(174,326),(330,170)]
d.line(ring, fill=(76,164,209,110), width=4, joint="curve")
d.line([(336,190),(688,190),(830,332)], fill=(110,216,240,175), width=4)
d.line([(194,680),(335,834),(550,834)], fill=(118,99,232,165), width=4)
shapes = [([(278,680),(278,340),(354,296),(354,636)],(56,222,245,255)),
          ([(354,296),(430,296),(670,617),(670,730),(594,686),(354,365)],(72,169,245,255)),
          ([(670,617),(670,340),(746,296),(746,680),(670,730)],(150,126,255,255))]
glow = Image.new("RGBA", im.size)
g = ImageDraw.Draw(glow)
for poly,c in shapes:
    g.polygon(poly, fill=c)
im = Image.alpha_composite(im.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(26)))
d = ImageDraw.Draw(im)
for poly,c in shapes:
    d.polygon(poly, fill=c)
d.line([(278,340),(354,296),(430,296)], fill=(188,249,255,255), width=5)
d.line([(670,340),(746,296),(746,440)], fill=(216,205,255,255), width=5)
d.line([(355,309),(595,633)], fill=(147,226,255,220), width=3)
im = im.convert("RGB")
res = Path("android/app/src/main/res")
for density,size in {"mdpi":48,"hdpi":72,"xhdpi":96,"xxhdpi":144,"xxxhdpi":192}.items():
    im.resize((size,size), Image.Resampling.LANCZOS).save(res/("mipmap-"+density)/"ic_launcher.png")
ios = Path("ios/Runner/Assets.xcassets/AppIcon.appiconset")
for item in json.loads((ios/"Contents.json").read_text())["images"]:
    if "filename" not in item:
        continue
    size = int(round(float(item["size"].split("x")[0])*float(item["scale"].replace("x",""))))
    im.resize((size,size), Image.Resampling.LANCZOS).save(ios/item["filename"])
fg = Image.new("RGBA",(432,432))
mark = Image.new("RGBA",(1024,1024))
m = ImageDraw.Draw(mark)
for poly,c in shapes:
    m.polygon(poly, fill=c)
mark = mark.crop((230,250,794,770)).resize((244,225), Image.Resampling.LANCZOS)
fg.alpha_composite(mark,((432-244)//2,(432-225)//2))
drawable = res/"drawable-nodpi"
drawable.mkdir(exist_ok=True)
fg.save(drawable/"nexews_foreground.png")
adaptive = res/"mipmap-anydpi-v26"
adaptive.mkdir(exist_ok=True)
(adaptive/"ic_launcher.xml").write_text("""<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@color/nexews_icon_background"/>
  <foreground android:drawable="@drawable/nexews_foreground"/>
</adaptive-icon>""")
(res/"values"/"icon_colors.xml").write_text('<resources><color name="nexews_icon_background">#080F22</color></resources>')
Path("tools/nexews_icon_preview.png").write_bytes((ios/"Icon-App-1024x1024@1x.png").read_bytes())
