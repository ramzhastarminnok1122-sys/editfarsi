import cv2, numpy as np, os
os.makedirs('assets/cutouts', exist_ok=True)
names = ['truck','turbine','caliper','pallet']
for name in names:
    img = cv2.imread(f'assets/cutouts_raw/{name}.jpg')  # BGR
    h,w = img.shape[:2]
    mask = np.zeros((h,w), np.uint8)
    # rect with margin 4%
    x0,y0 = int(w*0.04), int(h*0.04); x1,y1 = int(w*0.96), int(h*0.96)
    bgd = np.zeros((1,65), np.float64); fgd = np.zeros((1,65), np.float64)
    cv2.grabCut(img, mask, (x0,y0,x1-x0,y1-y0), bgd, fgd, 6, cv2.GC_INIT_WITH_RECT)
    alpha = np.where((mask==cv2.GC_FGD)|(mask==cv2.GC_PR_FGD), 255, 0).astype(np.uint8)
    # largest foreground component only
    n, lab, stats, _ = cv2.connectedComponentsWithStats((alpha>0).astype(np.uint8), 8)
    if n>1:
        largest = 1+np.argmax(stats[1:, cv2.CC_STAT_AREA])
        alpha = np.where(lab==largest,255,0).astype(np.uint8)
    # feather edges slightly
    alpha = cv2.GaussianBlur(alpha,(3,3),0)
    alpha = np.clip((alpha.astype(np.int16)-40)*2,0,255).astype(np.uint8)
    # trim bbox
    ys,xs = np.where(alpha>10)
    pad=8
    xa,xb = max(xs.min()-pad,0), min(xs.max()+pad,w)
    ya,yb = max(ys.min()-pad,0), min(ys.max()+pad,h)
    rgba = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
    out = np.dstack([rgba[ya:yb,xa:xb], alpha[ya:yb,xa:xb]])
    cv2.imwrite(f'assets/cutouts/{name}.png', cv2.cvtColor(out, cv2.COLOR_RGBA2BGRA))
    print(name, out.shape)
# arc kept as-is for screen blending; also make luminance-alpha version
img = cv2.imread('assets/cutouts_raw/arc.jpg')
print('arc', img.shape)
# contact sheet over magenta
sheet = np.full((900,1600,3),(255,0,255),dtype=np.uint8)
positions = [(10,10),(410,10),(810,10),(1210,10)]
for (name,(x,y)) in zip(names,positions):
    im = cv2.imread(f'assets/cutouts/{name}.png', cv2.IMREAD_UNCHANGED)
    if im.shape[1]>380:
        s=380/im.shape[1]; im=cv2.resize(im,(380,int(im.shape[0]*s)))
    hh=min(im.shape[0],880); ww=im.shape[1]
    a = im[:hh,:ww,3:4].astype(np.float32)/255
    region = sheet[y:y+hh, x:x+ww].astype(np.float32)
    sheet[y:y+hh, x:x+ww] = (im[:hh,:ww,:3].astype(np.float32)*a + region*(1-a)).astype(np.uint8)
cv2.imwrite('.inspect_cutouts.jpg', sheet)
print('sheet done')
