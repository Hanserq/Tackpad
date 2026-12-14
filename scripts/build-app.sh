#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

UNIVERSAL=false
MAKE_ZIP=false
MAKE_DMG=false
for arg in "$@"; do
    case "$arg" in
        --universal) UNIVERSAL=true ;;
        --zip) MAKE_ZIP=true ;;
        --dmg) MAKE_DMG=true ;;
        --release-zip) UNIVERSAL=true; MAKE_ZIP=true ;;
        --release-all) MAKE_ZIP=true; MAKE_DMG=true ;;
    esac
done

CACHE_ROOT="${TACKPAD_CACHE_ROOT:-/tmp/tackpad-cache}"
mkdir -p "$CACHE_ROOT/pm" "$CACHE_ROOT/cfg" "$CACHE_ROOT/sec"
export CLANG_MODULE_CACHE_PATH="$CACHE_ROOT"
export SWIFT_MODULE_CACHE_PATH="$CACHE_ROOT"
export TMPDIR="$CACHE_ROOT"

SWIFTPM_FLAGS=(
    --disable-sandbox
    --cache-path "$CACHE_ROOT/pm"
    --config-path "$CACHE_ROOT/cfg"
    --security-path "$CACHE_ROOT/sec"
)
if [ "$UNIVERSAL" = true ]; then
    SWIFTPM_FLAGS+=(--arch arm64 --arch x86_64)
fi

echo "==> Building release binary..."
swift build -c release "${SWIFTPM_FLAGS[@]}"

BIN_PATH="$(swift build -c release "${SWIFTPM_FLAGS[@]}" --show-bin-path)/Tackpad"
APP_DIR="$ROOT_DIR/dist/Tackpad.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Tackpad"
strip -S -x "$MACOS_DIR/Tackpad"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
chmod +x "$MACOS_DIR/Tackpad"

echo "==> Generating AppIcon.icns..."
python3 - "$RES_DIR/AppIcon.icns" <<'PY'
import struct, sys, zlib

out_icns = sys.argv[1]
specs = [
    (b"icp4", 16),
    (b"ic11", 32),
    (b"icp5", 32),
    (b"ic12", 64),
    (b"icp6", 64),
    (b"ic07", 128),
    (b"ic13", 256),
    (b"ic08", 256),
    (b"ic14", 512),
    (b"ic09", 512),
    (b"ic10", 1024),
]

def rr_dist(x, y, x0, y0, x1, y1, r):
    dx = max((x0 + r) - x, 0.0, x - (x1 - r))
    dy = max((y0 + r) - y, 0.0, y - (y1 - r))
    return (dx * dx + dy * dy) ** 0.5 - r

def render_png(size):
    pad = size * 0.09
    r = size * 0.20
    x0, y0, x1, y1 = pad, pad, size - pad, size - pad
    border_w = max(1.2, size * 0.015)

    # Inner trackpad bezel
    px0, py0, px1, py1 = size * 0.19, size * 0.24, size * 0.81, size * 0.76
    pr = size * 0.11
    phw = max(0.75, size * 0.017)

    # Dual edge rails (left: brightness warm cream-coral, right: volume sakura pink)
    rail_w = size * 0.068
    rail_h = size * 0.34
    ry0 = (size - rail_h) * 0.5
    ry1 = ry0 + rail_h
    rr = rail_w * 0.5
    lx0 = size * 0.265
    lx1 = lx0 + rail_w
    rx1 = size * 0.735
    rx0 = rx1 - rail_w

    rows = []
    for py in range(size):
        y = py + 0.5
        row = bytearray([0])
        for px in range(size):
            x = px + 0.5
            dist = rr_dist(x, y, x0, y0, x1, y1, r)
            if dist > 0.7:
                row.extend((0, 0, 0, 0))
                continue
            alpha = 255 if dist < -0.7 else int(max(0.0, min(1.0, 0.7 - dist)) / 1.4 * 255)
            if -border_w <= dist <= 0.7:
                cr, cg, cb = 85, 64, 75
            else:
                gt = max(0.0, min(1.0, (x + y) / (2.0 * size)))
                cr = int(38 * (1.0 - gt) + 18 * gt)
                cg = int(29 * (1.0 - gt) + 13 * gt)
                cb = int(35 * (1.0 - gt) + 17 * gt)

            pdist = abs(rr_dist(x, y, px0, py0, px1, py1, pr)) - phw
            if pdist <= 0.6:
                pcov = 1.0 if pdist < -0.6 else max(0.0, min(1.0, (0.6 - pdist) / 1.2))
                pb = pcov * 0.24
                cr = int(cr * (1.0 - pb) + 255 * pb)
                cg = int(cg * (1.0 - pb) + 255 * pb)
                cb = int(cb * (1.0 - pb) + 255 * pb)

            ldist = rr_dist(x, y, lx0, ry0, lx1, ry1, rr)
            if ldist <= 0.6:
                blend = 1.0 if ldist < -0.6 else max(0.0, min(1.0, (0.6 - ldist) / 1.2))
                t = max(0.0, min(1.0, (y - ry0) / max(1.0, rail_h)))
                pr_c = 255
                pg_c = int(228 * (1 - t) + 179 * t)
                pb_c = int(220 * (1 - t) + 153 * t)
                cr = int(cr * (1 - blend) + pr_c * blend)
                cg = int(cg * (1 - blend) + pg_c * blend)
                cb = int(cb * (1 - blend) + pb_c * blend)

            rdist = rr_dist(x, y, rx0, ry0, rx1, ry1, rr)
            if rdist <= 0.6:
                blend = 1.0 if rdist < -0.6 else max(0.0, min(1.0, (0.6 - rdist) / 1.2))
                t = max(0.0, min(1.0, (y - ry0) / max(1.0, rail_h)))
                pr_c = 255
                pg_c = int(209 * (1 - t) + 107 * t)
                pb_c = int(220 * (1 - t) + 139 * t)
                cr = int(cr * (1 - blend) + pr_c * blend)
                cg = int(cg * (1 - blend) + pg_c * blend)
                cb = int(cb * (1 - blend) + pb_c * blend)

            row.extend((cr, cg, cb, alpha))
        rows.append(bytes(row))

    raw = b"".join(rows)
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")

cache = {}
chunks = []
for tag, px in specs:
    if px not in cache:
        cache[px] = render_png(px)
    png_data = cache[px]
    chunks.append(tag + struct.pack(">I", 8 + len(png_data)) + png_data)

body = b"".join(chunks)
icns = b"icns" + struct.pack(">I", 8 + len(body)) + body
with open(out_icns, "wb") as f:
    f.write(icns)
PY

echo "==> Signing Tackpad.app..."
SIGN_IDENTITY="-"
if security find-identity -v -p codesigning 2>/dev/null | grep -q "Tackpad Local Dev"; then
    SIGN_IDENTITY="Tackpad Local Dev"
fi
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "==> Built: $APP_DIR (signed with: $SIGN_IDENTITY)"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$CONTENTS_DIR/Info.plist")"
if [ "$UNIVERSAL" = true ]; then
    ARCH_LABEL="universal"
else
    ARCH_LABEL="$(uname -m)"
fi

if [ "$MAKE_ZIP" = true ]; then
    ZIP_PATH="$ROOT_DIR/dist/Tackpad-v${VERSION}-${ARCH_LABEL}.zip"
    rm -f "$ZIP_PATH"
    ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"
    echo "==> Packaged release archive: $ZIP_PATH"
fi

if [ "$MAKE_DMG" = true ]; then
    DMG_STAGE="$ROOT_DIR/.build/dmg-stage-$ARCH_LABEL"
    DMG_PATH="$ROOT_DIR/dist/Tackpad-v${VERSION}-${ARCH_LABEL}.dmg"
    rm -rf "$DMG_STAGE" "$DMG_PATH"
    mkdir -p "$DMG_STAGE"
    cp -R "$APP_DIR" "$DMG_STAGE/Tackpad.app"
    ln -s /Applications "$DMG_STAGE/Applications"

    if diskutil image create from --format UDZO --volumeName "Tackpad" "$DMG_STAGE" "$DMG_PATH" 2>/dev/null; then
        echo "==> Packaged DMG: $DMG_PATH"
    else
        hdiutil create -volname "Tackpad" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH"
        echo "==> Packaged DMG: $DMG_PATH"
    fi
    rm -rf "$DMG_STAGE"
fi
