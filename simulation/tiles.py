import math, urllib.request, os
from PIL import Image
Z=17
def tile(lat,lon):
    n=2**Z; x=(lon+180)/360*n; y=(1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*n; return x,y
x0,y0=tile(30.3622,76.3545); x1,y1=tile(30.3468,76.3765)
tx0,ty0,tx1,ty1=int(x0),int(y0),int(x1),int(y1)
W=(tx1-tx0+1)*256; H=(ty1-ty0+1)*256
img=Image.new('RGB',(W,H))
for tx in range(tx0,tx1+1):
    for ty in range(ty0,ty1+1):
        p=f'tiles/{Z}_{tx}_{ty}.png'
        if not os.path.exists(p):
            req=urllib.request.Request(f'https://tile.openstreetmap.org/{Z}/{tx}/{ty}.png',headers={'User-Agent':'ThaparAutoSimulation/1.0 (student project video)'})
            open(p,'wb').write(urllib.request.urlopen(req,timeout=30).read())
        img.paste(Image.open(p).convert('RGB'),((tx-tx0)*256,(ty-ty0)*256))
img.save('map.png'); open('map_origin.txt','w').write(f'{Z} {tx0} {ty0}')
print(W,H,(tx1-tx0+1)*(ty1-ty0+1),'tiles')
