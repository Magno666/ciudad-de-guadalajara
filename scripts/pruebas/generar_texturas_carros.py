from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 29)
for name in ['compacto','sedan','taxi','pickup','patrulla','combi']:
 p=Path('recursos/vehiculos')/name;p.mkdir(parents=True,exist_ok=True)
 im=Image.new('RGBA',(512,128),(0,0,0,0));d=ImageDraw.Draw(im)
 # door seams, handles and lower protective strip
 for x in ([165,340] if name not in ('pickup','combi') else ([180] if name=='pickup' else [180,365])):
  d.line((x,8,x,119),fill=(24,31,35,190),width=3)
  d.rounded_rectangle((x-49,24,x-13,30),radius=3,fill=(25,30,32,240))
 d.line((8,110,504,110), fill=(25,30,32,190),width=4)
 if name=='patrulla':
  d.rectangle((10,65,502,103),fill=(25,65,140,245));d.text((192,65),'POLICÍA',font=font,fill='white',stroke_width=0)
 if name=='taxi':
  d.rectangle((10,91,502,105),fill=(25,40,70,230))
 if name=='combi':
  d.line((365,8,365,119),fill=(20,25,28,240),width=4)
 im.save(p/'detalles.png',optimize=True)
