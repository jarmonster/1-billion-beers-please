import sys, os
from PIL import Image
T = os.path.join(os.environ["TMPDIR"], "acts/statues_c"); i = [Image.open(T + "/statue_%s.png" % k) for k in sys.argv[2:]]; o = Image.new("RGB", (1840, 640 * len(i)))
for k, x in enumerate(i): o.paste(x, (0, 640 * k))
o.save(sys.argv[1])
