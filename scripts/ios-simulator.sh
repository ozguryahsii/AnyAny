#!/usr/bin/env bash
# AnyAny'yi bu Mac'teki iPhone simülatörüne kurar. Kablo, Apple hesabı ve
# imza gerekmez. Mağazaya ya da başka bir yere hiçbir şey göndermez.
#
#   cd AnyAny && git checkout claude/modest-clarke-itv0ge && git pull
#   ./scripts/ios-simulator.sh
#
# Simülatör seçimi VulneMobil'in scripts/iphone.sh --simulator komutuyla
# aynıdır: açık bir iPhone simülatörü varsa o, yoksa en yeni iOS sürümündeki
# ilk iPhone. Önce VulneMobil'i kurarsan AnyAny aynı simülatöre gelir.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
APP="$ROOT/app"

say()  { printf '\n\033[1m==> %s\033[0m\n' "$1"; }
stop() { printf '\n\033[31m%s\033[0m\n' "$1" >&2; exit 1; }

[ "$(uname)" = Darwin ] || stop "Bu betik yalnızca Mac'te çalışır."

say "1/4 Xcode"
[ -d /Applications/Xcode.app ] || stop "Xcode yok. App Store'dan Xcode'u kur, bir kez aç, sonra bu betiği tekrar çalıştır."
xcrun --sdk iphonesimulator --show-sdk-path > /dev/null 2>&1 || stop "Xcode'un simülatör bileşenleri eksik. Şunu çalıştır, sonra tekrar dene:
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -runFirstLaunch"
echo "Xcode hazır: $(xcodebuild -version | head -1)"

say "2/4 Flutter ve CocoaPods"
if ! command -v brew > /dev/null; then
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -x "$b" ] && eval "$("$b" shellenv)" && break
  done
fi
if ! command -v flutter > /dev/null; then
  command -v brew > /dev/null || stop "Flutter ve Homebrew yok. https://brew.sh adresindeki komutla Homebrew'u kur, sonra tekrar dene."
  echo "Flutter kuruluyor (bir kerelik, birkaç dakika sürer)..."
  brew install --cask flutter
fi
if ! command -v pod > /dev/null; then
  command -v brew > /dev/null || stop "CocoaPods yok. Homebrew'u kurup tekrar dene."
  brew install cocoapods
fi
flutter config --no-analytics > /dev/null 2>&1 || true
echo "$(flutter --version 2>/dev/null | head -1)"

say "3/4 Simülatör"
found=$(xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(runtime):
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
phones = [d for runtime in sorted((r for r in devices if "iOS-" in r), key=version, reverse=True)
          for d in devices[runtime] if d["name"].startswith("iPhone")]
pick = next((d for d in phones if d["state"] == "Booted"), phones[0] if phones else None)
if pick: print(pick["udid"], pick["name"])
') || true
[ -n "$found" ] || stop "iPhone simülatörü yok. Xcode > Settings > Components bölümünden iOS'u indir, sonra betiği yeniden çalıştır."
read -r sim sim_name <<<"$found"
xcrun simctl boot "$sim" 2>/dev/null || true
xcrun simctl bootstatus "$sim" > /dev/null || stop "Simülatör açılmadı: $sim_name. Simulator uygulamasını kapatıp betiği yeniden çalıştır."
# Simulator, Xcode'un içindedir; hiç açılmamışsa macOS onu adıyla bulamaz.
open -a Simulator --args -CurrentDeviceUDID "$sim" 2>/dev/null ||
  open "$(xcode-select -p)/Applications/Simulator.app" --args -CurrentDeviceUDID "$sim" ||
  echo "Simulator penceresi açılamadı; uygulama yine de simülatöre kurulacak."
echo "Simülatör: $sim_name"

say "4/4 Derleme ve kurulum"
log="$HOME/Library/Caches/AnyAny/simulator.log"
mkdir -p "$(dirname "$log")"
(
  cd "$APP"
  flutter pub get
  flutter build ios --simulator --debug
) > "$log" 2>&1 || stop "Derleme başarısız. Ayrıntılar: $log"
runner="$APP/build/ios/iphonesimulator/Runner.app"
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$runner/Info.plist")
xcrun simctl install "$sim" "$runner"
xcrun simctl launch "$sim" "$bundle" > /dev/null
echo "AnyAny kuruldu ve açıldı: $sim_name"

vm=
for id in com.vulnemobil.deneme com.vulnemobil.app; do
  xcrun simctl get_app_container "$sim" "$id" > /dev/null 2>&1 && vm=$id && break
done
if [ -n "$vm" ]; then
  echo "VulneMobil de bu simülatörde kurulu ($vm). Düğme görünecek."
else
  printf '\n\033[33m%s\033[0m\n' "VulneMobil bu simülatörde kurulu değil, bu yüzden \"VulneMobil ile incele\" düğmesi görünmez.
VulneMobil klasöründe ./scripts/iphone.sh --simulator çalıştır; aynı simülatöre kurulur.
Sonra AnyAny'yi kapatıp açman yeterli."
fi

cat <<EOF

Deneme:
  1) AnyAny'de kutuya bir sunucunun IP'sini ya da site adresini yaz (ör. https://ornek.com) ve Tara'ya bas.
  2) Açık portların altında yazılım ve sürüm görünür (ör. nginx 1.18.0).
  3) "VulneMobil ile incele"ye dokun: VulneMobil o ürün ve sürümle açılır.
EOF
