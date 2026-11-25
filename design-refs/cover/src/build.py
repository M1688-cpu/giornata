# usage: python3 build.py <src.html> <out.html> <img.jpg> <p5 path in page> <fonts dir in page>
import base64,sys
srcp,out,img,p5,fonts=sys.argv[1:6]
s=open(srcp,encoding='utf-8').read()
b=base64.b64encode(open(img,'rb').read()).decode()
s=s.replace('__IMG__','data:image/jpeg;base64,'+b).replace('__P5__',p5).replace('__FONTS__',fonts)
open(out,'w',encoding='utf-8').write(s)
