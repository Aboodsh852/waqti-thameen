# the two logos as SVG symbols: the app's own vector drawing, and the association's picture as it stands
import re,base64,sys,json
R='C:/Users/user/Documents/Codex/2026-12-15/kotlin-swiftui/outputs/waqti-thameen/android/app/src/main/res/'
import xml.etree.ElementTree as E
A='{http://schemas.android.com/apk/res/android}'; P='{http://schemas.android.com/aapt}'
def vec(f):
    t=E.parse(R+'drawable/'+f+'.xml').getroot(); defs=[]; n=[0]
    def hexa(c): return ('#'+c[3:],int(c[1:3],16)/255) if len(c)==9 else (c,1)
    def go(e):
        o=''
        for x in e:
            if x.tag=='group':
                tx,ty,sx,sy=[float(x.get(A+k,d)) for k,d in (('translateX',0),('translateY',0),('scaleX',1),('scaleY',1))]; o+=f'<g transform="translate({tx} {ty}) scale({sx} {sy})">{go(x)}</g>'
            elif x.tag=='path':
                fill=x.get(A+'fillColor'); g=x.find(P+'attr/gradient'); op=1
                if g is not None:
                    n[0]+=1; i=f'{f}{n[0]}'; st=[(s.get(A+'offset'),s.get(A+'color')) for s in g.findall('item')] or [('0',g.get(A+'startColor')),('1',g.get(A+'endColor'))]
                    stops=''.join(f'<stop offset="{a}" stop-color="{hexa(c)[0]}" stop-opacity="{hexa(c)[1]:.2f}"/>' for a,c in st)
                    defs.append(f'<linearGradient id="{i}" gradientUnits="userSpaceOnUse" x1="{g.get(A+"startX")}" y1="{g.get(A+"startY")}" x2="{g.get(A+"endX")}" y2="{g.get(A+"endY")}">{stops}</linearGradient>'); fill=f'url(#{i})'
                elif fill: fill,op=hexa(fill)
                s=x.get(A+'strokeColor'); ex=f' stroke="{hexa(s)[0]}" stroke-width="{x.get(A+"strokeWidth")}"' if s else ''
                o+=f'<path d="{x.get(A+"pathData")}" fill="{fill or "none"}"{ex}'+(f' fill-opacity="{op:.2f}"' if op<1 else '')+(' fill-rule="evenodd"' if x.get(A+'fillType')=='evenOdd' else '')+'/>'
        return o
    body=go(t); return dict(w=float(t.get(A+'viewportWidth')),h=float(t.get(A+'viewportHeight')),body=body,defs=''.join(defs))
out={'mark':vec('ic_mark'),'word':vec('wordmark'),'irtiqa':'data:image/png;base64,'+base64.b64encode(open(R+'drawable-nodpi/irtiqa.png','rb').read()).decode()}
out['fonts']={k:base64.b64encode(open(R+'font/'+k+'.ttf','rb').read()).decode() for k in ('taha','kingdom','plex')}
json.dump(out,open(sys.argv[1],'w')); print({k:(len(json.dumps(v))) for k,v in out.items()}, set(re.findall(r'fill="(#[^"]+)"',out['mark']['body'])))
