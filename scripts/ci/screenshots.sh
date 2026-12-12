#!/bin/bash
# Installs the simulator build, loads the fictional sample data and captures each main screen.
# Usage: scripts/ci/screenshots.sh <simulator-udid> <path/to/SecondBrain.app> <output-dir>
set -euo pipefail

UDID="$1"
APP="$2"
OUT="$3"
mkdir -p "$OUT"
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance dark
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
# Skip the keyboard's first-run "slide to type" tip so it doesn't cover the screen.
for domain in com.apple.Preferences com.apple.keyboard.preferences; do
  xcrun simctl spawn "$UDID" defaults write "$domain" DidShowContinuousPathIntroduction -bool true || true
  xcrun simctl spawn "$UDID" defaults write "$domain" DidShowGestureKeyboardIntroduction -bool true || true
done
xcrun simctl install "$UDID" "$APP"
# A freshly booted simulator shows one-time system banners ("Ready for Apple Intelligence"…) for a while.
# Launch once to let them pass, then start over so Home is captured clean.
xcrun simctl launch "$UDID" "$BUNDLE" -uiTesting -sampleData -sampleSchedule -sampleRole >/dev/null
sleep 45
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
xcrun simctl launch "$UDID" "$BUNDLE" -uiTesting -sampleData -sampleSchedule -sampleRole >/dev/null
sleep 20

shot() {
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$1.png" >/dev/null 2>&1
  echo "captured $1"
}

# Each screen is a fresh launch straight onto that screen (test mode only), because opening
# links from outside the app makes iOS ask "Open in Coach Spark?" and blocks the screen.
screen() {
  local name="$1" link="$2" wait="${3:-14}"
  for attempt in 1 2 3 4; do
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    # shellcheck disable=SC2086
    xcrun simctl launch "$UDID" "$BUNDLE" -uiTesting -sampleData -sampleSchedule -sampleRole ${EXTRA_ARGS:-} -openURL "secondbrain://$link" >/dev/null
    sleep $((wait + attempt * 5))
    shot "$name"
    # Still launching, or still on Home? The slow simulator missed the screen — retry with more time.
    if ! python3 scripts/ci/screen_check.py "$OUT/01-home.png" "$OUT/$name.png"; then return; fi
    echo "  $name not ready yet (attempt $attempt)"
  done
  # Say so instead of quietly keeping a shot of Home under the wrong name.
  echo "::warning::$name still looked like Home after 4 tries; the screenshot may be wrong"
  echo "- ⚠️ $name still looked like Home after 4 tries" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
}

shot 01-home
screen 02-capture-hand-off "capture?text=Have%20Stock%202%20work%20the%20remix%20by%20end%20of%20shift" 11
screen 03-capture-safety "capture?text=Pre-use%20inspection%20on%20the%20walkie%20stacker%20before%20Black%20Friday" 11
screen 04-capture-asap "capture?text=Restock%20the%20water%20on%20aisle%2012%20ASAP" 11
screen 05-tasks tasks
screen 06-team associates
screen 07-notes notes
screen 08-season-planner season
screen 09-store-terms terms
screen 10-store-terms-search "terms?q=FTPR"
screen 11-end-my-shift shift 10
screen 12-planner planner 10
screen 13-weekly-review review 10
screen 14-settings settings
IMPORT_TEXT="Subject%3A%20Market%20walk%20follow-up%0ATotal%20store%3A%0A-%20Clear%20all%20fire%20exits%20and%20keep%20Action%20Alley%20open%20for%20Black%20Friday%0AFood%0A-%20Fill%20the%20holes%20in%20dairy%20and%20frozen%20by%20Wednesday%0A-%20Rotate%20the%20bread%20aisle%20and%20pull%20out%20of%20date%20product%0AFresh%3A%0A-%20Wet%20wall%20needs%20culling%2C%20fix%20signage%20by%20tomorrow%0A%0APlease%20send%20me%20the%20pallet%20drop%20map%20by%20Friday."
screen 15-import-review "import?text=$IMPORT_TEXT" 12
screen 16-routines routines
screen 17-standards standards
screen 18-standards-search "standards?q=egg" 8
screen 19-floor-walk walk
screen 20-import-scan-speak import
EXTRA_ARGS="-sampleWeather" screen 21-weather-alert home
screen 22-huddle huddle
screen 23-timeline timeline
screen 24-standards-freezer "standards?q=freezer%20door" 8
EXTRA_ARGS="-stockingRole" screen 25-team-planner team 8
EXTRA_ARGS="-gmRole" screen 26-planner-gm-coach team 8

ls -la "$OUT"
