#!/usr/bin/env python3
"""Texturas originales de monumentos; requiere Pillow. Salida determinista."""
from PIL import Image, ImageDraw, ImageFilter
import random, math
from pathlib import Path

N = 512
random.seed(927)
out = Path('recursos/texturas/monumentos')
mats = Path('recursos/materiales/monumentos')
out.mkdir(parents=True, exist_ok=True); mats.mkdir(parents=True, exist_ok=True)

def base(color, amount=16, scale=64):
    small = Image.new('RGB', (scale, scale))
    small.putdata([tuple(max(0,min(255,c+random.randint(-amount,amount))) for c in color) for _ in range(scale*scale)])
    return small.resize((N,N), Image.Resampling.BICUBIC)

def repeat_edges(im):
    # La banda mezclada hace que valor y derivada se aproximen en los bordes.
    for axis in (0,1):
        for i in range(32):
            a = (32-i)/64
            if axis == 0:
                left=im.crop((i,0,i+1,N)); right=im.crop((N-1-i,0,N-i,N))
                im.paste(Image.blend(left,right,a),(i,0)); im.paste(Image.blend(right,left,a),(N-1-i,0))
            else:
                top=im.crop((0,i,N,i+1)); bot=im.crop((0,N-1-i,N,N-i))
                im.paste(Image.blend(top,bot,a),(0,i)); im.paste(Image.blend(bot,top,a),(0,N-1-i))
    return im

def save(name, im, rough=0.8, metal=0, roughmap=None):
    im=repeat_edges(im.convert('RGB')); im.save(out/(name+'.png'), optimize=True)
    lines=['[gd_resource type="StandardMaterial3D" load_steps=%d format=3]'%(3 if roughmap else 2),'',f'[ext_resource type="Texture2D" path="res://recursos/texturas/monumentos/{name}.png" id="1"]']
    if roughmap: lines.append(f'[ext_resource type="Texture2D" path="res://recursos/texturas/monumentos/{roughmap}.png" id="2"]')
    lines += ['', '[resource]', 'albedo_texture = ExtResource("1")',f'metallic = {metal}',f'roughness = {rough}', 'texture_repeat = true']
    if roughmap: lines += ['roughness_texture = ExtResource("2")','roughness_texture_channel = 0']
    (mats/(name+'.tres')).write_text('\n'.join(lines)+'\n')

# Bronce envejecido y rugosidad correlacionada con la pátina.
bronze=base((108,85,54),24,32); p=bronze.load(); rough=Image.new('RGB',(N,N)); rp=rough.load()
for y in range(N):
 for x in range(N):
  v=(math.sin(x*math.tau/137+y*math.tau/213)+math.sin(x*math.tau/79-y*math.tau/153)+math.sin(x*math.tau/231+y*math.tau/91))/3
  if v > .18:
   p[x,y]=(int(57+v*24),int(100+v*35),int(78+v*26)); r=int(175+v*45)
  else:r=120
  rp[x,y]=(r,r,r)
save('bronce_rugosidad',rough); save('bronce_patina',bronze,.9,.7,'bronce_rugosidad')

def stone(name,color,slab=False):
 im=base(color,20,128); d=ImageDraw.Draw(im)
 if slab:
  for y in range(0,N,128):
   d.line((0,y,N,y),fill=(95,82,76),width=3)
   for x in range(-128 if (y//128)%2 else 0,N,256):d.line((x,y,x,y+128),fill=(95,82,76),width=3)
 else:
  for y in range(0,N,128):
   d.line((0,y,N,y),fill=(120,105,99),width=2)
   for x in range(-128 if (y//128)%2 else 0,N,256):d.line((x,y,x,y+128),fill=(120,105,99),width=2)
 save(name,im)
stone('cantera_rosa_muro',(189,148,137)); stone('cantera_gris_muro',(163,162,153)); stone('cantera_rosa_piso',(180,137,125),True); stone('cantera_gris_piso',(155,153,144),True)

# Diseños completos con marco neutro repetible.
im=base((105,101,93),8); d=ImageDraw.Draw(im); cx=cy=256
for radius,fill in [(208,(48,43,39)),(193,(186,165,130)),(180,(38,46,51))]:d.ellipse((cx-radius,cy-radius,cx+radius,cy+radius),fill=fill)
colors=[(39,77,111),(150,53,43),(192,146,66),(64,109,91)]
for k in range(16):
 a=2*math.pi*k/16; x=cx+128*math.cos(a); y=cy+128*math.sin(a)
 d.ellipse((x-32,y-32,x+32,y+32),fill=(27,29,31)); d.ellipse((x-25,y-25,x+25,y+25),fill=colors[k%4]); d.line((cx,cy,x,y), fill=(28,29,30),width=6)
d.ellipse((212,212,300,300),fill=(186,155,92),outline=(23,25,26),width=7); save('roseton_gotico',im,.65)
im=base((102,98,91),8); d=ImageDraw.Draw(im)
d.rectangle((100,155,412,465),fill=(28,29,29)); d.polygon([(100,155),(256,35),(412,155)],fill=(28,29,29))
d.rectangle((112,160,400,453),fill=(38,72,98)); d.polygon([(112,160),(256,51),(400,160)],fill=(38,72,98))
for y in range(144,450,54):
 for x in range(120,400,56):d.polygon([(x,y+25),(x+25,y),(x+50,y+25),(x+25,y+50)],fill=colors[((x//56)+(y//54))%4],outline=(25,25,27),width=4)
d.line((256,56,256,454),fill=(26,26,26),width=9); save('vitral_gotico',im,.55)
im=base((130,123,108),10); d=ImageDraw.Draw(im); d.ellipse((52,52,460,460),fill=(59,52,43));d.ellipse((65,65,447,447),fill=(220,210,177))
for k in range(12):
 a=k*math.tau/12-math.pi/2; d.line((256+145*math.cos(a),256+145*math.sin(a),256+175*math.cos(a),256+175*math.sin(a)),fill=(50,42,36),width=8)
d.line((256,256,256,143),fill=(40,37,34),width=7); d.line((256,256,322,293),fill=(40,37,34),width=9); d.ellipse((248,248,264,264),fill=(40,37,34));save('reloj_torre',im)
im=base((210,168,48),10);d=ImageDraw.Draw(im)
for y in range(0,N,64):
 for x in range(0,N,64):
  c=(42,77,113) if ((x//64+y//64)%4==0) else (215,173,48); d.rectangle((x+2,y+2,x+61,y+61),fill=c);d.line((x,y,x+64,y),fill=(120,112,85),width=3);d.line((x,y,x,y+64),fill=(120,112,85),width=3)
save('azulejo_amarillo_azul',im,.5)
im=base((151,151,144),18,128);d=ImageDraw.Draw(im)
for y in (0,256):
 d.line((0,y,512,y),fill=(118,118,113),width=3)
 for x in (128,384):d.ellipse((x-5,y+115,x+5,y+125),fill=(94,95,91))
save('concreto_aparente',im)
im=base((89,54,32),17,64);d=ImageDraw.Draw(im)
for x in range(0,N,128):
 d.rectangle((x+5,5,x+122,507),outline=(49,29,19),width=6); d.rectangle((x+20,25,x+107,487),outline=(150,101,60),width=4)
 for y in (60,210,360):d.rectangle((x+32,y,x+95,y+100),outline=(48,28,17),width=5)
save('madera_portada',im)
im=base((100,96,89),28,128);d=ImageDraw.Draw(im)
for _ in range(4500):
 x=random.randrange(N);y=random.randrange(N);r=random.randrange(1,5);c=random.choice([(77,75,71),(142,137,126),(115,111,103),(65,65,62)]);d.ellipse((x-r,y-r,x+r,y+r),fill=c)
save('balasto',im)
im=base((77,59,43),18,64);d=ImageDraw.Draw(im)
for y in range(0,N,128):
 d.rectangle((0,y+12,N,y+116),fill=(83,63,45),outline=(45,37,29),width=4)
 for _ in range(25):
  x=random.randrange(N); yy=y+random.randrange(18,110); d.line((x,yy,x+random.randrange(8,70),yy+random.randrange(-2,3)),fill=(110,82,53),width=1)
save('durmientes',im)
im=base((166,164,154),14,128);d=ImageDraw.Draw(im)
for y in range(0,N,128):d.line((0,y,N,y),fill=(113,113,107),width=3)
for x in range(0,N,128):d.line((x,0,x,N),fill=(113,113,107),width=3)
save('concreto_anden',im)
