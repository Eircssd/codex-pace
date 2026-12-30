#!/usr/bin/env python3
"""Regenerate the original Codex Pace artwork (requires Pillow and macOS iconutil)."""
from pathlib import Path
import math
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Assets"
ASSETS.mkdir(exist_ok=True)
S = 2
N = 1024 * S
def scaled(xs): return tuple(round(x*S) for x in xs)

# Native-style floating tile with a low-key dark-indigo gradient.
mask = Image.new("L", (N,N))
ImageDraw.Draw(mask).rounded_rectangle(scaled((92,82,932,922)), radius=220*S, fill=255)
shadow = Image.new("L", (N,N))
ImageDraw.Draw(shadow).rounded_rectangle(scaled((92,105,932,945)), radius=220*S, fill=105)
shadow = shadow.filter(ImageFilter.GaussianBlur(24*S))
canvas = Image.new("RGBA", (N,N), (8,13,22,0))
canvas.putalpha(shadow)
tile = Image.new("RGBA", (N,N))
d = ImageDraw.Draw(tile)
top, bottom = (43,59,80), (16,25,40)
for y in range(N):
    t = min(1,max(0,(y/S-82)/840))
    c = tuple(round(a+(b-a)*t) for a,b in zip(top,bottom))
    d.line((0,y,N,y), fill=(*c,255))
tile.putalpha(mask)
canvas = Image.alpha_composite(canvas,tile)
d = ImageDraw.Draw(canvas)
d.rounded_rectangle(scaled((94,84,930,920)),radius=218*S,outline=(255,255,255,35),width=2*S)

# Two complementary arcs: quota used (mint) and time elapsed (cool blue).
# The sweep is measured from the same origin; the offset shows pacing at a glance.
cx,cy = 512,502
def arc(radius,start,end,width,color):
    d.arc(scaled((cx-radius,cy-radius,cx+radius,cy+radius)),start,end,fill=color,width=round(width*S))
    r=radius-width/2
    for theta in (start,end):
        a=math.radians(theta); x=cx+r*math.cos(a); y=cy+r*math.sin(a)
        d.ellipse(scaled((x-width/2,y-width/2,x+width/2,y+width/2)),fill=color)
arc(305,135,405,78,(63,80,99,255))
arc(190,135,405,65,(63,80,99,255))
arc(305,135,320,78,(91,220,171,255))
arc(190,135,270,65,(124,177,255,255))

# A compact center dot anchors the mark and remains legible at small sizes.
d.ellipse(scaled((484,474,540,530)),fill=(240,246,255,255))
img=canvas.resize((1024,1024),Image.Resampling.LANCZOS)
img.save(ASSETS/"AppIcon.png",optimize=True)
with tempfile.TemporaryDirectory() as td:
    iconset=Path(td)/"AppIcon.iconset"; iconset.mkdir()
    for size in (16,32,128,256,512):
        for density in (1,2):
            name=f"icon_{size}x{size}"+("@2x" if density==2 else "")+".png"
            img.resize((size*density,size*density),Image.Resampling.LANCZOS).save(iconset/name)
    subprocess.run(["iconutil","-c","icns",str(iconset),"-o",str(ASSETS/"AppIcon.icns")],check=True)
img.save(ASSETS/"AppIcon.ico",sizes=[(16,16),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])
