#!/usr/bin/env bash
# AnyAny'yi kendi iPhone'una kurar. Mac'te, Terminal'de çalıştır:
#
#   cd AnyAny && git checkout claude/modest-clarke-itv0ge && git pull
#   ./scripts/ios-xcode.sh          # derle ve kabloyla bağlı iPhone'a kur
#   ./scripts/ios-xcode.sh open     # Xcode'u aç, oradan ▶ ile kur
#
# Eksik araçları (Flutter, CocoaPods) Homebrew ile kendisi kurar. Xcode'u ve
# Homebrew'u kurmaz: onlar için ne yapacağını yazar ve durur.
#
# İsteğe bağlı ayarlar:
#   APPLE_DEVELOPMENT_TEAM=XXXXXXXXXX  birden çok Apple ekibin varsa hangisi
#   ANYANY_BUNDLE_ID=com.adin.anyany   uygulama kimliği başka hesapta kayıtlıysa
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
APP="$ROOT/app"

say()  { printf '\n\033[1m==> %s\033[0m\n' "$1"; }
stop() { printf '\n\033[31m%s\033[0m\n' "$1" >&2; exit 1; }

[ "$(uname)" = Darwin ] || stop "Bu betik yalnızca Mac'te çalışır."

say "1/5 Xcode"
if [ ! -d /Applications/Xcode.app ]; then
  stop "Xcode yok. App Store'dan Xcode'u kur, bir kez aç (ek bileşenleri kurmasına izin ver), sonra bu betiği tekrar çalıştır."
fi
if ! xcrun --sdk iphoneos --show-sdk-path > /dev/null 2>&1; then
  stop "Xcode'un iPhone bileşenleri eksik. Şunu çalıştır, sonra tekrar dene:
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -runFirstLaunch"
fi
echo "Xcode hazır: $(xcodebuild -version | head -1)"

say "2/5 Homebrew, Flutter, CocoaPods"
if ! command -v brew > /dev/null; then
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -x "$b" ] && eval "$("$b" shellenv)" && break
  done
fi
if ! command -v brew > /dev/null; then
  stop "Homebrew yok. https://brew.sh adresindeki tek satırlık komutla kur, sonra bu betiği tekrar çalıştır."
fi
if ! command -v flutter > /dev/null; then
  echo "Flutter kuruluyor (bir kerelik, birkaç dakika sürer)..."
  brew install --cask flutter
fi
command -v pod > /dev/null || brew install cocoapods
flutter config --no-analytics > /dev/null 2>&1 || true
echo "$(flutter --version 2>/dev/null | head -1)"

say "3/5 İmza (Apple ID)"
if [ -z "${APPLE_DEVELOPMENT_TEAM:-}" ]; then
  if ! security find-identity -v -p codesigning 2>/dev/null | grep -q "Apple Development"; then
    stop "Bu Mac'te imza sertifikası yok. Bir kez şunu yap:
  1) Xcode → Settings (⌘,) → Accounts → + → Apple ID ile giriş yap.
  2) Listeden '(Personal Team)' satırını seç → Manage Certificates… → + → Apple Development.
  Sonra bu betiği tekrar çalıştır."
  fi
  # Ekip numarası sertifikanın OU alanıdır (10 harf/rakam).
  TEAMS=$(security find-certificate -a -c "Apple Development" -p 2>/dev/null |
    awk '/BEGIN CERT/{c=""} {c=c $0 "\n"} /END CERT/{printf "%s", c | "openssl x509 -noout -subject"; close("openssl x509 -noout -subject")}' 2>/dev/null |
    sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | sort -u)
  APPLE_DEVELOPMENT_TEAM=$(echo "$TEAMS" | head -1)
  if [ "$(echo "$TEAMS" | grep -c .)" -gt 1 ]; then
    echo "Bu Mac'te birden çok ekip var: $(echo "$TEAMS" | tr '\n' ' ')"
    echo "İlki kullanılıyor. Başkasını seçmek için: APPLE_DEVELOPMENT_TEAM=XXXXXXXXXX ./scripts/ios-xcode.sh"
  fi
fi
if [ -z "$APPLE_DEVELOPMENT_TEAM" ]; then
  stop "Ekip numarası (Team ID) bulunamadı. Xcode → Settings → Accounts → Apple ID'ni seç;
  '(Personal Team)' yanındaki 10 karakterlik kodu kullanarak tekrar çalıştır:
  APPLE_DEVELOPMENT_TEAM=XXXXXXXXXX ./scripts/ios-xcode.sh"
fi
echo "Ekip (Team ID): $APPLE_DEVELOPMENT_TEAM"

{
  echo "// scripts/ios-xcode.sh tarafından oluşturuldu; git'e girmez."
  echo "DEVELOPMENT_TEAM = $APPLE_DEVELOPMENT_TEAM"
  echo "CODE_SIGN_STYLE = Automatic"
  if [ -n "${ANYANY_BUNDLE_ID:-}" ]; then
    echo "ANYANY_BUNDLE_ID = $ANYANY_BUNDLE_ID"
  fi
} > "$APP/ios/Flutter/Signing.xcconfig"
[ -n "${ANYANY_BUNDLE_ID:-}" ] && echo "Uygulama kimliği: $ANYANY_BUNDLE_ID"

say "4/5 Bağımlılıklar"
cd "$APP"
flutter pub get

if [ "${1:-}" = open ]; then
  flutter build ios --config-only --release > /dev/null
  echo "Xcode açılıyor. Üstten iPhone'unu seç, ▶ (Run) düğmesine bas."
  open ios/Runner.xcworkspace
  exit 0
fi

say "5/5 Derle ve iPhone'a kur"
echo "Sürüm: $(git -C "$ROOT" log -1 --format='%h %s')"
echo "iPhone kabloyla bağlı ve kilidi açık olsun. İlk seferde telefonda 'Bu bilgisayara güven' de."
DEVICE=$(flutter devices --machine 2>/dev/null | /usr/bin/python3 -c '
import json, sys
try:
    devices = json.load(sys.stdin)
except Exception:
    devices = []
ios = [d for d in devices if d.get("targetPlatform") == "ios" and d.get("isSupported", True)]
print(ios[0]["id"] if ios else "")
')
if [ -z "$DEVICE" ]; then
  stop "Bağlı iPhone bulunamadı. Kontrol et:
  - Kablo takılı, telefonun kilidi açık, 'Bu bilgisayara güven' onaylandı.
  - iOS 16+: Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu açık (telefon yeniden başlar).
  - Gerekirse Xcode → Window → Devices and Simulators'da telefon görünüyor mu?
  Sonra bu betiği tekrar çalıştır."
fi
echo "Cihaz: $DEVICE"
echo
echo "Kurulduktan sonra uygulama telefonda açılır. Bu penceredeki bağlantıyı kesmek için 'q' tuşuna bas."
echo "İlk açılışta 'Güvenilmeyen geliştirici' derse: iPhone Ayarlar → Genel → VPN ve Aygıt Yönetimi → Apple ID'n → Güven."
flutter run --release -d "$DEVICE"
