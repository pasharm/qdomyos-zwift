# Test only (T-894). The Dynamic Island of one simulated iPhone from two screenshots of the same screen:
# with the device mask painted black (xcrun simctl io screenshot --mask black) and without it
# (--mask ignored). The pixels that differ are the mask: the rounded corners of the screen and the
# island (or the notch). The island is the part of it in the middle of the top edge with a gap above it
# (a notch touches the top edge). Prints one line of the table of lockscreen.mm, or the reason there is
# none. usage: python ios_island_measure.py <masked.png> <plain.png> <model identifier> <scale> <name>
import sys

from PIL import Image


def main():
    masked_path, plain_path, model, scale, name = sys.argv[1:6]
    scale = float(scale)
    masked = Image.open(masked_path).convert("RGB")
    plain = Image.open(plain_path).convert("RGB")
    if masked.size != plain.size:
        print(f"// {name} ({model}): screenshots of different size {masked.size} {plain.size}")
        return 2
    width, height = masked.size
    m = masked.load()
    p = plain.load()

    def is_mask(x, y):
        r, g, b = m[x, y]
        return r < 8 and g < 8 and b < 8 and p[x, y] != m[x, y]

    # middle column from the top: the first run of mask pixels in the top 15 %
    cx = width // 2
    top = None
    for y in range(int(height * 0.15)):
        if is_mask(cx, y):
            top = y
            break
    if top is None:
        print(f"// {name} ({model}): no cutout in the middle of the top edge")
        return 0
    if top == 0:
        print(f"// {name} ({model}): a notch (touches the top edge), not an island")
        return 0
    bottom = top
    while bottom + 1 < height and is_mask(cx, bottom + 1):
        bottom += 1
    mid = (top + bottom) // 2
    left = cx
    while left - 1 >= 0 and is_mask(left - 1, mid):
        left -= 1
    right = cx
    while right + 1 < width and is_mask(right + 1, mid):
        right += 1
    w_pt = (right + 1 - left) / scale
    h_pt = (bottom + 1 - top) / scale
    top_pt = top / scale
    centre_pt = (left + right + 1) / 2 / scale
    screen_pt = width / scale
    off = centre_pt - screen_pt / 2
    print(f'    {{"{model}", {screen_pt:g}, {top_pt:.2f}, {w_pt:.2f}, {h_pt:.2f}}}, // {name}'
          f' (px {left},{top}-{right},{bottom} at @{scale:g}, centre off by {off:+.2f} pt)')
    return 0


if __name__ == "__main__":
    sys.exit(main())
