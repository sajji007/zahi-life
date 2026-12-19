import sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 1024
def lerp(a, b, t): return tuple(int(a[i] + (b[i]-a[i])*t) for i in range(3))
C1, C2, C3 = (18, 73, 168), (79, 70, 229), (124, 58, 237)

def gradient(size):
    img = Image.new('RGB', (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2*(size-1))
            px[x, y] = lerp(C1, C2, t*2) if t < 0.5 else lerp(C2, C3, (t-0.5)*2)
    return img

def z_shape(size, scale=1.0):
    """A bold, rounded Z as a mask, centred."""
    m = Image.new('L', (size*4, size*4), 0)  # draw big then downsample for smooth edges
    d = ImageDraw.Draw(m)
    W = size*4
    s = scale
    cx = cy = W/2
    w, h, t = 0.46*W*s, 0.50*W*s, 0.12*W*s
    x0, y0, x1, y1 = cx-w/2, cy-h/2, cx+w/2, cy+h/2
    r = t*0.45
    d.rounded_rectangle([x0, y0, x1, y0+t], r, fill=255)
    d.rounded_rectangle([x0, y1-t, x1, y1], r, fill=255)
    d.polygon([(x1-t*1.15, y0+t*0.6), (x1, y0+t*0.6), (x0+t*1.15, y1-t*0.6), (x0, y1-t*0.6)], fill=255)
    return m.resize((size, size), Image.LANCZOS)

def leaf(size, scale=1.0):
    m = Image.new('L', (size*4, size*4), 0)
    d = ImageDraw.Draw(m)
    W = size*4
    cx, cy, r = W*(0.5+0.25*scale), W*(0.5-0.25*scale), W*0.075*scale
    d.ellipse([cx-r, cy-r, cx+r, cy+r], fill=255)
    return m.resize((size, size), Image.LANCZOS)

def foreground(size, scale):
    """White glossy Z with a soft shadow and a green dot, on transparent."""
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    zm = z_shape(size, scale)
    sh = zm.filter(ImageFilter.GaussianBlur(size*0.02))
    shadow = Image.new('RGBA', (size, size), (10, 10, 60, 0))
    shadow.putalpha(sh.point(lambda v: int(v*0.55)))
    out.alpha_composite(shadow, (0, int(size*0.022)))
    white = Image.new('RGBA', (size, size), (255, 255, 255, 255))
    # subtle vertical shade on the Z for a raised feel
    shade = Image.new('L', (1, size))
    for y in range(size): shade.putpixel((0, y), int(255 - 28*(y/size)))
    shade = shade.resize((size, size))
    zcol = Image.merge('RGBA', (shade, shade, Image.new('L', (size, size), 255), zm))
    out.alpha_composite(zcol)
    lm = leaf(size, scale)
    green = Image.new('RGBA', (size, size), (22, 163, 74, 255)); green.putalpha(lm)
    gl = Image.new('RGBA', (size, size), (0, 0, 0, 0)); gs = lm.filter(ImageFilter.GaussianBlur(size*0.015))
    gl.putalpha(gs.point(lambda v: int(v*0.5)))
    out.alpha_composite(gl, (0, int(size*0.012)))
    out.alpha_composite(green)
    return out

def background(size):
    bg = gradient(size).convert('RGBA')
    gloss = Image.new('L', (size, size), 0)
    d = ImageDraw.Draw(gloss)
    d.ellipse([-size*0.3, -size*0.85, size*1.3, size*0.42], fill=60)
    gloss = gloss.filter(ImageFilter.GaussianBlur(size*0.09))
    bg = Image.composite(Image.new('RGBA', (size, size), (255, 255, 255, 255)), bg, gloss)
    return bg

def legacy(size):
    big = 1024
    bg = background(big)
    fg = foreground(big, 1.0)
    bg.alpha_composite(fg)
    mask = Image.new('L', (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle([20, 20, big-20, big-20], radius=230, fill=255)
    out = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    out.paste(bg, (0, 0), mask)
    return out.resize((size, size), Image.LANCZOS)

res = sys.argv[1]
dens = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
big_bg = background(1024)
big_fg = foreground(1024, 0.66)  # adaptive safe zone: 66 of 108 dp
for k, f in dens.items():
    d = os.path.join(res, f'mipmap-{k}')
    os.makedirs(d, exist_ok=True)
    legacy(int(48*f)).save(os.path.join(d, 'ic_launcher.png'))
    n = int(108*f)
    big_bg.resize((n, n), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_background.png'))
    big_fg.resize((n, n), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_foreground.png'))
play = background(1024); play.alpha_composite(foreground(1024, 1.0)); play.convert('RGB').resize((512, 512), Image.LANCZOS).save(sys.argv[2])
