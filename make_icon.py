from PIL import Image, ImageDraw

SIZE = 256
OUT_PNG = r"C:\Users\61433\WorkBuddy\2026-12-20-03-20-19\XiXiMenuManager_icon.png"
OUT_ICO = r"C:\Users\61433\WorkBuddy\2026-12-20-03-20-19\XiXiMenuManager.ico"

img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

# 圆角渐变底板
mask = Image.new("L", (SIZE, SIZE), 0)
md = ImageDraw.Draw(mask)
md.rounded_rectangle((10, 10, 246, 246), radius=58, fill=255)

grad = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
gd = ImageDraw.Draw(grad)
for y in range(SIZE):
    t = y / (SIZE - 1)
    r = int(38 + 46 * t)
    g = int(30 + 24 * t)
    b = int(78 + 82 * t)
    gd.line((0, y, SIZE, y), fill=(r, g, b, 255))
img.paste(grad, (0, 0), mask)

d = ImageDraw.Draw(img)

# 三条菜单线
for y in (92, 122, 152):
    d.rounded_rectangle((48, y, 166, y + 13), radius=6, fill=(118, 222, 255, 255))

# 鼠标指针
cursor = [
    (116, 62),
    (116, 176),
    (143, 148),
    (163, 188),
    (184, 178),
    (164, 139),
    (204, 135),
]
d.polygon(cursor, fill=(255, 255, 255, 255))
d.line(cursor + [cursor[0]], fill=(24, 22, 52, 255), width=4, joint="curve")

# 小高光点
d.ellipse((186, 70, 202, 86), fill=(255, 220, 120, 255))

img.save(OUT_PNG)
img.save(
    OUT_ICO,
    format="ICO",
    sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
)
print(OUT_PNG)
print(OUT_ICO)
