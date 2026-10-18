import sys
from PIL import Image, ImageDraw, ImageFont
from fontTools.ttLib import TTFont

FONT = '/System/Library/Fonts/SFNSRounded.ttf'
cmap = TTFont(FONT).getBestCmap()
print('has peso glyph:', 0x20B1 in cmap)

TEAL = (15, 118, 110, 255)
WHITE = (255, 255, 255, 255)

def draw(size, glyph_ratio, rounded, bg=True):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if bg:
        if rounded:
            d.rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * 0.22), fill=TEAL)
        else:
            d.rectangle([0, 0, size, size], fill=TEAL)
    def make(px):
        f = ImageFont.truetype(FONT, px)
        f.set_variation_by_name('Heavy')
        return f
    probe = make(size)
    pb = d.textbbox((0, 0), '₱', font=probe)
    font = make(int(size * size * glyph_ratio / (pb[3] - pb[1])))
    box = d.textbbox((0, 0), '₱', font=font)
    w, h = box[2] - box[0], box[3] - box[1]
    d.text(((size - w) / 2 - box[0], (size - h) / 2 - box[1]), '₱', font=font, fill=WHITE)
    return img

out = sys.argv[1]
draw(1024, 0.56, False).save(f'{out}/icon.png')            # full-bleed square for launcher icons
draw(1024, 0.40, False, bg=False).save(f'{out}/foreground.png')  # adaptive icon foreground (transparent)
draw(1024, 0.46, False).save(f'{out}/maskable.png')
