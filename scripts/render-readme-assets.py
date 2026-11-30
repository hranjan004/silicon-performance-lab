"""Generate README illustrations with Pillow. Animations are explanatory, not live captures."""
from pathlib import Path
import json
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'docs/assets';OUT.mkdir(parents=True,exist_ok=True)
def font(size,bold=False):
    paths=[f'/System/Library/Fonts/Supplemental/Arial{" Bold" if bold else ""}.ttf',f'/usr/share/fonts/truetype/dejavu/DejaVuSans{"-Bold" if bold else ""}.ttf']
    for p in paths:
        if Path(p).exists():return ImageFont.truetype(p,size)
    return ImageFont.load_default()
BG='#13231d';INK='#eff3e8';MUTED='#acb8aa';GREEN='#c4e6a2'
def text(d,xy,s,size=20,color=INK,bold=False):d.text(xy,s,font=font(size,bold),fill=color)
frames=[]
for step in range(32):
    im=Image.new('RGB',(1000,440),BG);d=ImageDraw.Draw(im)
    text(d,(42,28),'SILICON / PERFORMANCE LAB',16,GREEN,True)
    text(d,(42,64),'Follow the work. Measure the result.',34,INK,True)
    text(d,(42,119),'Apple silicon inference + custom FPGA graphics',21,MUTED)
    labels=[('DEFINE','Known workloads'),('EXECUTE','CPU / ANE / FPGA'),('VERIFY','Outputs + timing'),('EXPLORE','Local JS dashboard')]
    phase=(step//8)%4
    for i,(a,b) in enumerate(labels):
        x=42+i*240;active=i==phase
        d.rounded_rectangle((x,188,x+216,302),radius=12,fill='#304938' if active else '#203329',outline=GREEN if active else '#415348',width=2)
        text(d,(x+17,208),a,18,GREEN,True);text(d,(x+17,250),b,17)
        if i<3:
            d.line((x+219,244,x+236,244),fill=MUTED,width=2)
            d.polygon([(x+236,244),(x+229,239),(x+229,249)],fill=MUTED)
    text(d,(42,345),'Measured Mac results  /  Simulated FPGA results  /  External power input',19,MUTED)
    text(d,(42,390),'Workflow illustration — not a live hardware recording',15,MUTED)
    frames.append(im)
frames[0].save(OUT/'workflow.png');frames[0].save(OUT/'workflow.gif',save_all=True,append_images=frames[1:],duration=140,loop=0,optimize=True)
record=json.loads((ROOT/'data/icebreaker-simulation.json').read_text());raw=bytes.fromhex(record['results'][2]['framebuffer_hex'])
frames=[]
for step in range(40):
    im=Image.new('RGB',(1000,470),BG);d=ImageDraw.Draw(im)
    text(d,(36,22),'iCEBreaker V1.1a + 12-bit DVI V1.1b',30,INK,True)
    text(d,(36,68),'Rasterization illustration from validated RTL framebuffer bytes',18,MUTED)
    rows=min(64,(step+1)*2)
    x0,y0,scale=40,122,5
    d.rectangle((x0,y0,x0+319,y0+319),fill='#111811')
    for y in range(rows):
        for x in range(64):
            if raw[(y*64+x)//8]&(1<<(x%8)):d.rectangle((x0+x*scale,y0+y*scale,x0+(x+1)*scale-1,y0+(y+1)*scale-1),fill='#44ff88')
    if rows<64:d.line((x0,y0+rows*scale,x0+319,y0+rows*scale),fill=GREEN,width=2)
    text(d,(407,132),'64 x 64 framebuffer',27,INK,True)
    text(d,(407,180),'4,096 pixel tests / 4,096 simulated cycles',21)
    text(d,(407,222),'25.125 MHz configured system clock',21)
    text(d,(407,264),'640 x 480 DVI output / 59.82 Hz calculated',21)
    text(d,(407,326),'Animation is slowed for explanation.',18,MUTED)
    text(d,(407,358),'Board benchmarks passed; display confirmed.',18,GREEN)
    text(d,(407,402),'Power and energy: not measured.',18,MUTED)
    frames.append(im)
frames[-1].save(OUT/'raster.png');frames[0].save(OUT/'raster.gif',save_all=True,append_images=frames[1:],duration=100,loop=0,optimize=True)
print('Generated four README assets')
