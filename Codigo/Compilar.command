#!/bin/zsh
set -eu
cd "$(dirname "$0")"
CACHE="$(mktemp -d "${TMPDIR:-/tmp}/buzon.XXXXXXXX")"
trap 'rm -rf "$CACHE"' EXIT
BUILD="$PWD/Compilacion"
APP="$CACHE/Buzon.app"
EXT="$APP/Contents/PlugIns/EntradaWidget.appex"
SIGN="${BUZON_SIGN:--}"
TEAM="${BUZON_TEAM:-}"
if [[ "$SIGN" != "-" && ! "$TEAM" =~ ^[A-Z0-9]{10}$ ]]; then
  echo "Falta el código de equipo de diez caracteres en BUZON_TEAM."
  exit 1
fi
if [[ "$SIGN" == "-" && -n "$TEAM" ]]; then
  echo "El grupo compartido requiere una identidad de firma válida en BUZON_SIGN."
  exit 1
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$EXT/Contents/MacOS" "$EXT/Contents/Resources"
export CLANG_MODULE_CACHE_PATH="${SWIFT_MODULE_CACHE:-$CACHE/modules}"
opts=(-swift-version 6 -target "$(uname -m)-apple-macos14.4" -module-cache-path "$CLANG_MODULE_CACHE_PATH" -O -framework WidgetKit -framework SwiftUI)
echo "Compilando el widget nativo…"
swiftc "$opts[@]" -parse-as-library -application-extension -framework Foundation -Xlinker -e -Xlinker _NSExtensionMain -Xlinker -u -Xlinker _main -module-name EntradaWidget Fuentes/Inbox.swift Comun/*.swift Widget/*.swift -o "$EXT/Contents/MacOS/EntradaWidget"
echo "Compilando la aplicación de la barra de menús…"
swiftc "$opts[@]" -module-name Buzon Fuentes/*.swift Comun/*.swift -o "$APP/Contents/MacOS/Buzon"
swiftc -swift-version 6 -module-cache-path "$CLANG_MODULE_CACHE_PATH" Icono.swift -o "$CACHE/crearIcono"
"$CACHE/crearIcono" "$APP/Contents/Resources/Buzon.icns"
cp Info.plist "$APP/Contents/Info.plist"
cp Widget/Info.plist "$EXT/Contents/Info.plist"
cp Widget/Extension.entitlements "$CACHE/widget.plist"
cp Buzon.entitlements "$CACHE/app.plist"
signopts=(--force --sign "$SIGN" --timestamp=none)
if [[ "$SIGN" != "-" ]]; then
  GROUP="$TEAM.ec.jose.buzon"
  for info in "$APP/Contents/Info.plist" "$EXT/Contents/Info.plist"; do
    /usr/libexec/PlistBuddy -c "Add :BuzonAppGroup string $GROUP" "$info"
  done
  for ent in "$CACHE/widget.plist" "$CACHE/app.plist"; do
    /usr/libexec/PlistBuddy -c "Add :com.apple.security.application-groups array" "$ent"
    /usr/libexec/PlistBuddy -c "Add :com.apple.security.application-groups:0 string $GROUP" "$ent"
  done
  signopts=(--force --sign "$SIGN" --options runtime)
  if [[ "$SIGN" = "Developer ID Application:"* ]]; then signopts+=(--timestamp); fi
  echo "Grupo para el widget y la app · $GROUP"
else
  echo "Firma local de prueba. La galería puede requerir una identidad de Apple."
fi
plutil -lint "$APP/Contents/Info.plist" "$EXT/Contents/Info.plist"
codesign "$signopts[@]" --entitlements "$CACHE/widget.plist" "$EXT"
codesign "$signopts[@]" --entitlements "$CACHE/app.plist" "$APP"
if [[ "$SIGN" != "-" ]]; then
  for bundle in "$EXT" "$APP"; do
    codesign -dv --verbose=3 "$bundle" 2>&1 | grep -Fxq "TeamIdentifier=$TEAM" || { echo "El equipo de la firma y el grupo no coinciden."; exit 1; }
  done
fi
codesign --verify --strict --deep --verbose=2 "$APP"
mkdir -p "$BUILD"
ditto "$APP" "$BUILD/Buzon.app"
codesign --verify --deep --verbose=2 "$BUILD/Buzon.app"
echo "Aplicación lista en $BUILD/Buzon.app"
