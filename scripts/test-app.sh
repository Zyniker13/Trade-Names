#!/bin/bash
# Builds the app without warnings and plays it in a simulator: scripts/test-app.sh iPhone|iPad
# Pictures of every screen go to .build/screens/<device>.
set -euo pipefail
cd "$(dirname "$0")/.."
FAMILY="${1:?say iPhone or iPad}"
RESULT=".build/$FAMILY.xcresult"

(cd App && xcodegen generate)
DEVICE=$(xcrun simctl list devices available | grep -E "^ +$FAMILY" | grep -vE 'SE|mini' | tail -1 |
    grep -oE '[A-F0-9]{8}(-[A-F0-9]{4}){3}-[A-F0-9]{12}' || true)
[ -n "$DEVICE" ] || { echo "test-app: no $FAMILY simulator" >&2; exit 1; }
echo "test-app: $(xcrun simctl list devices available | grep "$DEVICE")"

rm -rf "$RESULT"
status=0
xcodebuild test -project App/TradeNames.xcodeproj -scheme TradeNames -destination "id=$DEVICE" \
    -derivedDataPath .build/DerivedData -resultBundlePath "$RESULT" \
    SWIFT_TREAT_WARNINGS_AS_ERRORS=YES CODE_SIGNING_ALLOWED=NO 2>&1 | tee ".build/$FAMILY.log" |
    grep -E 'error:|warning:|Test Case|Executed|\*\* ' || true
status=${PIPESTATUS[0]}

mkdir -p ".build/screens/$FAMILY"
if [ -d "$RESULT" ]; then
    xcrun xcresulttool export attachments --path "$RESULT" --output-path ".build/screens/$FAMILY"
fi
exit "$status"
