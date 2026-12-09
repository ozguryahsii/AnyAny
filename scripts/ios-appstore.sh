#!/usr/bin/env bash
# AnyAny'nin App Store'a yüklenecek .ipa dosyasını üretir ve Transporter'da
# açar. Mac'te, Terminal'de çalıştır:
#
#   cd AnyAny && git pull
#   ./scripts/ios-appstore.sh
#
# Önce en az bir kez ./scripts/ios-xcode.sh çalışmış olmalı (imza ayarını o
# yazar). Ücretli Apple Developer Program üyeliği gerekir; ücretsiz
# "Personal Team" ile App Store'a yüklenemez.
#
# Her çalıştırmada yeni bir derleme numarası (YYYYAAGGSSDD) verilir; App
# Store aynı numarayı ikinci kez kabul etmez. Sürüm adı pubspec.yaml'dan
# gelir (ör. 1.0.0).
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
APP="$ROOT/app"
SIGNING="$APP/ios/Flutter/Signing.xcconfig"

say()  { printf '\n\033[1m==> %s\033[0m\n' "$1"; }
stop() { printf '\n\033[31m%s\033[0m\n' "$1" >&2; exit 1; }

[ "$(uname)" = Darwin ] || stop "Bu betik yalnızca Mac'te çalışır."
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  [ -x "$b" ] && eval "$("$b" shellenv)" && break
done
command -v flutter > /dev/null || stop "Flutter yok. Önce ./scripts/ios-xcode.sh çalıştır (kendisi kurar)."

say "1/4 İmza ayarı"
[ -f "$SIGNING" ] || stop "İmza ayarı yok. Önce bir kez ./scripts/ios-xcode.sh çalıştır."
TEAM=$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' "$SIGNING" | tr -d '[:space:]')
BUNDLE=$(sed -n 's/^ANYANY_BUNDLE_ID *= *//p' "$SIGNING" | tr -d '[:space:]')
BUNDLE=${BUNDLE:-dev.anyany.anyany}
[ -n "$TEAM" ] || stop "Signing.xcconfig içinde DEVELOPMENT_TEAM yok. ./scripts/ios-xcode.sh'ı tekrar çalıştır."
echo "Ekip (Team ID):    $TEAM"
echo "Uygulama kimliği:  $BUNDLE   ← App Store Connect'te bu seçilecek"

VERSION=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' "$APP/pubspec.yaml")
BUILD=$(date +%Y%m%d%H%M)
echo "Sürüm:             $VERSION ($BUILD)"

# Xcode 15.3+ "app-store-connect" der; eskisi "app-store".
XCODE=$(xcodebuild -version | sed -n 's/^Xcode \([0-9]*\)\.\([0-9]*\).*/\1\2/p')
METHOD=app-store-connect
[ "${XCODE:-0}" -lt 153 ] && METHOD=app-store

EXPORT_PLIST="$APP/build/ios/ExportOptions.plist"
mkdir -p "$(dirname "$EXPORT_PLIST")"
cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>$METHOD</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

say "2/4 Bağımlılıklar"
cd "$APP"
flutter pub get

say "3/4 App Store derlemesi (birkaç dakika sürer)"
rm -rf build/ios/ipa
if ! flutter build ipa --release \
  --build-name "$VERSION" --build-number "$BUILD" \
  --export-options-plist "$EXPORT_PLIST"; then
  stop "Derleme ya da imzalama başarısız. Sık sebepler:
  - Hesap ücretli Apple Developer Program üyesi değil (Personal Team App Store'a yükleyemez).
  - Xcode → Settings → Accounts'ta bu ekip için 'Apple Distribution' sertifikası yok:
    ekibi seç → Manage Certificates… → + → Apple Distribution, sonra tekrar çalıştır.
  - Uygulama kimliği ($BUNDLE) başka bir hesapta kayıtlı: ANYANY_BUNDLE_ID=com.adin.anyany
    ile ./scripts/ios-xcode.sh'ı bir kez çalıştırıp bu betiği tekrarla."
fi

IPA=$(ls build/ios/ipa/*.ipa 2>/dev/null | head -1)
[ -n "$IPA" ] || stop "IPA dosyası oluşmadı (build/ios/ipa boş)."

say "4/4 Transporter"
echo "Dosya: $APP/$IPA"
if [ -d /Applications/Transporter.app ]; then
  open -a Transporter "$IPA"
  echo "Transporter açıldı. Apple ID ile giriş yap → dosyada 'Deliver' (Teslim et)."
else
  open -R "$IPA"
  echo "Transporter bulunamadı; dosya Finder'da gösterildi. Transporter'ı Mac App Store'dan kur ve dosyayı içine sürükle."
fi
echo
echo "Yükleme bitince 10-30 dk içinde App Store Connect → AnyAny → TestFlight'ta derleme görünür."
echo "Adımların devamı: docs/app-store.md"
