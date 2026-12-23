from PIL import Image, ImageDraw, ImageFont
import os, math, random
S=4
font='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def F(n): return ImageFont.truetype(font,n*S)
def canvas(w,h):
 im=Image.new('RGBA',(w*S,h*S)); return im,ImageDraw.Draw(im)
def poly(d,p,fill,outline='#202333',width=2): d.polygon([(int(x*S),int(y*S)) for x,y in p],fill=fill,outline=outline,width=width*S)
def rect(d,b,fill,outline='#202333',width=2,r=0): d.rounded_rectangle(tuple(int(x*S) for x in b),radius=r*S,fill=fill,outline=outline,width=width*S)
def line(d,p,fill='#202333',width=3): d.line([(int(x*S),int(y*S)) for x,y in p],fill=fill,width=width*S,joint='curve')
def ellipse(d,b,fill,outline='#202333',width=2): d.ellipse(tuple(int(x*S) for x in b),fill=fill,outline=outline,width=width*S)
def text(d,xy,t,n,fill,anchor='mm',stroke=0,stroke_fill='#202333'): d.text(tuple(int(x*S) for x in xy),t,font=F(n),fill=fill,anchor=anchor,stroke_width=stroke*S,stroke_fill=stroke_fill)
def save(im,path,w,h): im.resize((w,h),Image.Resampling.LANCZOS).save(path)
icons=['agencia','taller','ropa','gimnasio','fonda','guarida','licenciado','carrera','mision','streaming','tren','hospital']
colors=['#f0ad51','#eb785c','#cc8fbd','#f0ad51','#ed8864','#81ae9a','#a5b9da','#f0ad51','#e4b65f','#d58eb5','#83c4cc','#ef817d']
for name,c in zip(icons,colors):
 im,d=canvas(64,64); ellipse(d,(3,3,61,61),c,width=3)
 if name=='agencia':
  poly(d,[(15,29),(32,15),(49,29)],'#f6edd2'); rect(d,(19,28,45,47),'#f6edd2'); rect(d,(28,35,36,47),'#4b6c79')
 elif name=='taller':
  line(d,[(22,18),(27,23),(24,28),(19,28),(41,48),(47,42),(27,22)],width=5); ellipse(d,(16,16,27,27),'#f7ead0')
 elif name=='ropa': poly(d,[(22,17),(27,15),(32,20),(37,15),(42,17),(50,25),(44,31),(41,28),(41,48),(23,48),(23,28),(20,31),(14,25)],'#f6edd2')
 elif name=='gimnasio':
  line(d,[(15,32),(49,32)],width=5); rect(d,(16,22,21,42),'#f6edd2'); rect(d,(22,19,27,45),'#f6edd2'); rect(d,(37,19,42,45),'#f6edd2'); rect(d,(43,22,48,42),'#f6edd2')
 elif name=='fonda':
  ellipse(d,(18,24,46,43),'#f6edd2'); line(d,[(15,27),(49,27)],width=3); line(d,[(25,20),(27,15)],width=2); line(d,[(34,20),(36,15)],width=2); line(d,[(22,46),(42,46)],width=3)
 elif name=='guarida':
  poly(d,[(13,32),(32,16),(51,32),(46,32),(46,48),(18,48),(18,32)],'#f6edd2'); rect(d,(27,34,37,48),'#4b6c79')
 elif name=='licenciado':
  ellipse(d,(24,14,40,30),'#f6edd2'); poly(d,[(17,48),(20,35),(28,31),(32,38),(36,31),(44,35),(47,48)],'#f6edd2'); poly(d,[(29,34),(35,34),(33,43),(31,43)],'#d16656')
 elif name=='carrera':
  line(d,[(20,16),(20,49)],width=3); poly(d,[(21,17),(46,17),(46,34),(21,34)],'#f6edd2');
  for x,y in [(22,18),(34,18),(28,25),(40,25)]: rect(d,(x,y,x+6,y+7),'#303444',None,0)
 elif name=='mision':
  poly(d,[(32,12),(37,25),(51,25),(40,34),(44,49),(32,40),(20,49),(24,34),(13,25),(27,25)],'#fff1ba')
 elif name=='streaming':
  rect(d,(15,20,49,44),'#f6edd2',r=5); poly(d,[(28,25),(28,39),(40,32)],'#d16656')
 elif name=='tren':
  rect(d,(19,14,45,45),'#f6edd2',r=6); rect(d,(23,19,41,29),'#73aeba',r=2); ellipse(d,(23,34,28,39),'#d16656'); ellipse(d,(36,34,41,39),'#d16656'); line(d,[(24,45),(20,50)],width=3); line(d,[(40,45),(44,50)],width=3)
 else:
  rect(d,(17,17,47,47),'#f6edd2',r=4); rect(d,(28,22,36,42),'#d16656',None,0); rect(d,(22,28,42,36),'#d16656',None,0)
 save(im,'recursos/ui/iconos/'+name+'.png',64,64)
logos=[('la_ahogada','LA AHOGADA','104.9','#b9503b','#f4c875','SOL Y SON'),('radio_minerva','RADIO MINERVA','88.8','#3c8c82','#f3d58d','CUMBIA'),('fama','FAMA','RADIO 100.0','#92424e','#f4c67a','POTENCIA'),('electro_chapu','ELECTRO CHAPU','107.7','#51458a','#6de0cf','FRECUENCIA'),('chismografo','CHISMÓGRAFO','1460 AM','#36627e','#f5dfa7','NOTICIAS')]
for fn,name,freq,bg,accent,tag in logos:
 im,d=canvas(256,256); ellipse(d,(8,8,248,248),'#202333',None,0); ellipse(d,(15,15,241,241),bg,accent,3); ellipse(d,(25,25,231,231),bg,'#202333',2)
 for x in range(50,210,16): line(d,[(x,77),(x,88-(x%3)*3)],accent,3)
 text(d,(128,60),tag,12,accent); rect(d,(19,94,237,160),'#202333',accent,2,6)
 size=18 if len(name)>12 else 21
 text(d,(128,126),name,size,'#fff4db'); text(d,(128,187),freq,20 if len(freq)>8 else 27,accent)
 save(im,'recursos/ui/radio/'+fn+'.png',256,256)
# Marco transparente para minimapa, centro vacío
im,d=canvas(256,256); ellipse(d,(5,5,251,251),'#202333'); ellipse(d,(14,14,242,242),'#e7bf78',None,0); ellipse(d,(21,21,235,235),(0,0,0,0),None,0); poly(d,[(128,1),(120,17),(136,17)],'#ee7658'); text(d,(128,37),'N',12,'#fff4db'); save(im,'recursos/ui/marco_minimapa.png',256,256)
# Death sign
im,d=canvas(1000,300); poly(d,[(29,47),(962,35),(979,249),(32,263)],'#262632','#e5bb74',5); poly(d,[(40,57),(949,48),(963,237),(45,250)],'#9c413d','#202333',4); text(d,(500,151),'TE FUNARON',92,'#fff0cf',stroke=3); save(im,'recursos/ui/te_funaron.png',1000,300)
# Skyline title
im,d=canvas(1920,1080)
for y in range(1080):
 t=y/1080; col=(int(44+160*t),int(53+80*t),int(82+25*t),255); d.rectangle((0,y*S,1920*S,(y+1)*S),fill=col)
ellipse(d,(1290,125,1670,505),'#f4bb77',None,0)
random.seed(23); x=0
while x<1920:
 w=random.randint(75,165); h=random.randint(80,230); rect(d,(x,750-h,x+w,950),'#424657',None,0); x+=w-2
# Cathedral central paired towers and dome
rect(d,(727,610,1193,920),'#303343',None,0)
for x in (770,1060):
 rect(d,(x,400,x+95,820),'#303343',None,0); poly(d,[(x-8,400),(x+47,270),(x+103,400)],'#303343',None,0); line(d,[(x+47,240),(x+47,290)],'#303343',6); line(d,[(x+32,255),(x+62,255)],'#303343',6)
 for y in (466,550,635): rect(d,(x+31,y,x+64,y+54),'#de9d6d',None,0,r=12)
ellipse(d,(865,500,1055,700),'#303343',None,0); rect(d,(0,890,1920,1080),'#262936',None,0)
text(d,(960,600),'CIUDAD DE',70,'#edb978',stroke=4); text(d,(960,715),'GUADALAJARA',140,'#fff0d1',stroke=5); text(d,(960,830),'HISTORIAS TAPATÍAS',56,'#fff0d1',stroke=4); save(im,'recursos/ui/titulo.png',1920,1080)
# sample
im,d=canvas(1200,940); d.rectangle((0,0,4800,3760),fill='#e9e3d8'); text(d,(50,35),'CIUDAD DE GUADALAJARA / INTERFAZ',24,'#202333',anchor='lm')
for i,n in enumerate(icons):
 x=50+(i%6)*190; y=75+(i//6)*115; a=Image.open('recursos/ui/iconos/'+n+'.png').resize((64*S,64*S)); im.alpha_composite(a,(x*S,y*S)); text(d,(x+32,y+83),n,12,'#202333')
for i,(fn,*_) in enumerate(logos):
 a=Image.open('recursos/ui/radio/'+fn+'.png').resize((160*S,160*S)); im.alpha_composite(a,((35+i*225)*S,315*S))
a=Image.open('recursos/ui/titulo.png').resize((640*S,360*S)); im.alpha_composite(a,(35*S,535*S))
a=Image.open('recursos/ui/te_funaron.png').resize((450*S,135*S)); im.alpha_composite(a,(720*S,545*S))
a=Image.open('recursos/ui/marco_minimapa.png').resize((190*S,190*S)); im.alpha_composite(a,(850*S,705*S)); save(im,'docs/arte/prueba_interfaz.png',1200,940)
