#!/bin/sh
# Runs an integration test (default integration_test/tour_test.dart) on
# macOS and screenshots the Day Art window at every step into the given
# folder (default: build/tour). Extra arguments go to `flutter test`.
#   tool/tour.sh build/tour
#   tool/tour.sh build/glass integration_test/launch_glass_test.dart --dart-define=GLASS_PALETTE=night
# TOUR_SCREEN=1 captures the window's screen region instead of the window
# alone, so behind-window glass shows the desktop (launch glass, §4).
# Needs Screen Recording permission for the app running this script.
set -e
cd "$(dirname "$0")/.."
OUT="${1:-build/tour}"
TEST="${2:-integration_test/tour_test.dart}"
[ $# -ge 2 ] && shift 2 || shift $#
mkdir -p "$OUT"
HANDSHAKE="$HOME/Library/Containers/art.dayart.dayArt/Data/Library/Caches/art.dayart.dayArt/dayart_tour"
rm -rf "$HANDSHAKE"

WINID_SWIFT="$(mktemp -d)/winid.swift"
cat > "$WINID_SWIFT" <<'EOF'
import CoreGraphics
let opts = CGWindowListOption(arrayLiteral: .optionOnScreenOnly, .excludeDesktopElements)
if let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] {
  for w in list where (w[kCGWindowOwnerName as String] as? String) == "day_art" && (w[kCGWindowLayer as String] as? Int) == 0 {
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    func n(_ k: String) -> Int { Int((b[k] as? Double) ?? Double(b[k] as? Int ?? 0)) }
    print(w[kCGWindowNumber as String]!, n("X"), n("Y"), n("Width"), n("Height")); break
  }
}
EOF

WINID="${WINID_SWIFT%.swift}"
swiftc -O "$WINID_SWIFT" -o "$WINID"

flutter test "$TEST" -d macos "$@" > "$OUT/test.log" 2>&1 &
TEST_PID=$!

while kill -0 $TEST_PID 2>/dev/null; do
  for req in "$HANDSHAKE"/req_*; do
    [ -e "$req" ] || continue
    name="${req##*/req_}"
    set -- $("$WINID")
    if [ -n "$1" ]; then
      if [ -n "$TOUR_SCREEN" ]; then
        screencapture -x -R"$2,$3,$4,$5" "$OUT/$name.png"
      else
        screencapture -x -o -l"$1" "$OUT/$name.png"
      fi
    fi
    rm -f "$req"
    touch "$HANDSHAKE/ack_$name"
  done
  sleep 0.1
done
wait $TEST_PID && echo "tour passed" || { echo "tour failed"; tail -40 "$OUT/test.log"; exit 1; }
