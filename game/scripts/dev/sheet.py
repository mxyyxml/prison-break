import sys, glob, os
from PIL import Image
d, out = sys.argv[1], sys.argv[2]
fs = sorted(glob.glob(os.path.join(d, '*.png')))
ims = [Image.open(f).resize((240, 180)) for f in fs]
W = 7; H = (len(ims) + W - 1) // W
s = Image.new('RGB', (240 * W, 180 * H))
for i, im in enumerate(ims): s.paste(im, ((i % W) * 240, (i // W) * 180))
s.save(out); print([os.path.basename(f)[:-4] for f in fs])
