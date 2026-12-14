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

def render_png(size):
    pad = size * 0.09
    r = size * 0.20
    x0, y0, x1, y1 = pad, pad, size - pad, size - pad
    inner_x0, inner_y0, inner_x1, inner_y1 = x0 + r, y0 + r, x1 - r, y1 - r

    bar_w = size * 0.12
    bar_h = size * 0.46
    bx0 = x1 - size * 0.16 - bar_w
    bx1 = bx0 + bar_w
    by0 = (size - bar_h) * 0.5
    by1 = by0 + bar_h
    br = bar_w * 0.5

    rows = []
    for py in range(size):
        y = py + 0.5
        row = bytearray([0])
        for px in range(size):
            x = px + 0.5
            dx = max(inner_x0 - x, 0.0, x - inner_x1)
            dy = max(inner_y0 - y, 0.0, y - inner_y1)
            dist = (dx * dx + dy * dy) ** 0.5 - r
            if dist > 0.7:
                row.extend((0, 0, 0, 0))
                continue
            alpha = 255 if dist < -0.7 else int(max(0.0, min(1.0, 0.7 - dist)) / 1.4 * 255)
            if -max(1.2, size * 0.015) <= dist <= 0.7:
                cr, cg, cb = 74, 58, 66
            else:
                cr, cg, cb = 24, 19, 22

            cdx = max((bx0 + br) - x, 0.0, x - (bx1 - br))
            cdy = max((by0 + br) - y, 0.0, y - (by1 - br))
            cdist = (cdx * cdx + cdy * cdy) ** 0.5 - br
            if cdist <= 0.6:
                blend = 1.0 if cdist < -0.6 else max(0.0, min(1.0, (0.6 - cdist) / 1.2))
                t = max(0.0, min(1.0, (y - by0) / max(1.0, bar_h)))
                pr = int(255 * (1 - t) + 255 * t)
                pg = int(212 * (1 - t) + 112 * t)
                pb = int(222 * (1 - t) + 144 * t)
                cr = int(cr * (1 - blend) + pr * blend)
                cg = int(cg * (1 - blend) + pg * blend)
                cb = int(cb * (1 - blend) + pb * blend)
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
