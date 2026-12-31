#!/bin/bash
# make_ipa.sh - build an unsigned IPA (arm64e + arm64e.x1) for sideload signing
# (ESign / Scarlet / Feather etc.). No Apple account or certificate needed.
# Output: out/jinsb.ipa
set -euo pipefail
cd "$(dirname "$0")/.."

python3 tools/make_source.py source --inline jinsb/default_source.json >/dev/null

xcodebuild -project jinsb.xcodeproj -scheme jinsb -configuration Debug -sdk iphoneos \
  -derivedDataPath build \
  DEVELOPMENT_TEAM="" CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  ARCHS=arm64e ONLY_ACTIVE_ARCH=NO build 2>&1 | grep -E " error:|BUILD (SUCCEEDED|FAILED)" || true

APP=build/Build/Products/Debug-iphoneos/jinsb.app
[ -d "$APP" ] || { echo "build failed: $APP missing"; exit 1; }

OUT=out; rm -rf "$OUT"; mkdir -p "$OUT/Payload"
cp -R "$APP" "$OUT/Payload/"

# same two-slice trick as tools/make_fat.sh, only without codesign
X="$OUT/Payload/$(basename "$APP")"; NAME=$(basename "$APP" .app)
cp "$X/$NAME" "$OUT/$NAME.arm64e"; cp "$X/$NAME" "$OUT/$NAME.x1"
python3 - "$OUT/$NAME.x1" <<'PY'
import sys, struct
p = sys.argv[1]; d = bytearray(open(p, 'rb').read())
assert struct.unpack_from('<II', d, 0) == (0xfeedfacf, 0x100000c), 'not a thin arm64 Mach-O'
sub = struct.unpack_from('<I', d, 8)[0]; assert sub & 0xffffff == 2, 'not arm64e'
struct.pack_into('<I', d, 8, (sub & 0xff000000) | 12); open(p, 'wb').write(d)
PY
lipo -create "$OUT/$NAME.arm64e" "$OUT/$NAME.x1" -output "$X/$NAME"
rm -f "$OUT/$NAME.arm64e" "$OUT/$NAME.x1"

(cd "$OUT" && zip -qry jinsb.ipa Payload) && rm -rf "$OUT/Payload"
ls -l "$OUT/jinsb.ipa"
