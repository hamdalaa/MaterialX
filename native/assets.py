# Generate native palette and scalable artwork from the web dashboard's local assets.
import re, json, colorsys, subprocess, sys
from pathlib import Path
dst=Path(sys.argv[1])
css=Path('web/style.css').read_text()
catalog=json.loads(subprocess.check_output([
    'node','--input-type=module','-e',
    "import {tones,motifs} from './web/themes.js'; console.log(JSON.stringify({tones,motifs}))"
]))
patterns=catalog['motifs']
(dst/'themes.json').write_text(json.dumps({'tones':catalog['tones'],'patterns':list(patterns)}))
palettes={}
for tone,h,h2 in re.findall(r'data-tone=(\w+)\]\{--h:(\d+);--h2:(\d+)',css):
    for dark,marker in enumerate(['body,.swatches button{','body.dark,.dark .swatches button{']):
        name=tone+str(dark)
        raw=css.split(marker)[1].split('}')[0].replace('var(--h)',h).replace('var(--h2)',h2)
        if tone=='slate':
            selector=('body.dark' if dark else 'body')+'[data-tone=slate],'
            raw+=css.split(selector)[1].split('{')[1].split('}')[0]
        palette={}
        for k,v in re.findall(r'--(\w+):([^;]+)',raw):
            if v.startswith('hsl'):
                hue,s,l=map(float,re.findall(r'\d+',v))
                v='#'+''.join('%02x'%round(255*c) for c in colorsys.hls_to_rgb(hue/360,l/100,s/100))
            if len(v)==4:v='#'+''.join(c*2 for c in v[1:])
            palette[k]=v
        palettes[name]=palette
        for label,paths in patterns.items():
            if not paths:continue
            stem=('' if label=='Bloom' else label)+name
            svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 720">'+paths+'</svg>'
            art=re.sub(r'var\(--(\w+)\)',lambda m:palette[m[1]],svg)
            # Previews keep the picker from decoding seven full-sized wallpapers on every click.
            for prefix,width in [('preview-',360),('',2000)]:
                output=dst/(prefix+stem+'.png')
                subprocess.run(['rsvg-convert','-w',str(width),'-o',str(output)],input=art.encode(),check=True)
assert set(palettes)=={tone+mode for tone in catalog['tones'] for mode in ['0','1']}
(dst/'colors.json').write_text(json.dumps(palettes))
logo=Path('web/mark.svg').read_text()
subprocess.run(['rsvg-convert','-w','200','-o',str(dst/'robot.png'),'web/mark.svg'],check=True)
icons=dst/'Icon.iconset'
icons.mkdir(exist_ok=True)
icon='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><rect width="88" height="88" x="6" y="6" rx="21" fill="#0b332c"/>'+logo.replace('<svg ','<svg width="70" height="49" x="15" y="24" ')+'</svg>'
for dim in [16,32,128,256,512]:
    for scale in [1,2]:
        file=icons/('icon_%dx%d%s.png'%(dim,dim,'@2x' if scale==2 else ''))
        subprocess.run(['rsvg-convert','-w',str(dim*scale),'-o',str(file)],input=icon.encode(),check=True)
subprocess.run(['iconutil','-c','icns',str(icons)],check=True)
