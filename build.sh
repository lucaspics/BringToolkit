#!/bin/bash
# Compila os fontes Swift e instala um .app bundle assinado num caminho estável.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

BIN="BringToolkit"
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macos15.0"

# Instala FORA do iCloud, num caminho estável — o TCC (Acessibilidade/Gravação de Tela)
# é muito mais confiável assim do que rodando de dentro do iCloud Drive.
INSTALL_DIR="$HOME/Applications"
APP="$INSTALL_DIR/BringToolkit.app"

# Identidade de assinatura. Uma identidade ESTÁVEL (Apple Development / Developer ID /
# self-signed) faz o grant de Acessibilidade persistir entre rebuilds. Ad-hoc funciona,
# mas quebra o grant a cada build (o cdhash muda). Prioridade:
#   1) $BRINGTOOLKIT_SIGN_ID (se você quiser forçar uma)
#   2) primeira identidade Apple Development / Developer ID / BringToolkit Dev encontrada
#   3) qualquer identidade de code signing válida
#   4) ad-hoc
if [ -n "${BRINGTOOLKIT_SIGN_ID:-}" ]; then
  SIGN_ARG="$BRINGTOOLKIT_SIGN_ID"
  SIGN_NOTE="identidade forçada: $BRINGTOOLKIT_SIGN_ID"
else
  HASH="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -E 'Apple Development|Developer ID|BringToolkit Dev' | head -1 \
    | grep -oE '[0-9A-F]{40}' | head -1)"
  [ -z "${HASH:-}" ] && HASH="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -oE '[0-9A-F]{40}' | head -1)"
  if [ -n "${HASH:-}" ]; then
    SIGN_ARG="$HASH"
    SIGN_NOTE="identidade estável ($HASH)"
  else
    SIGN_ARG="-"
    SIGN_NOTE="ad-hoc (⚠ reconceder Acessibilidade a cada rebuild)"
  fi
fi

# Usa o Xcode completo (SDK do macOS 15 + ScreenCaptureKit) sem exigir sudo.
if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

echo "▶ Compilando (${TARGET})..."
rm -rf "$APP" "$BIN"

# Shim Objective-C (captura de NSException — ver Sources/Core/ObjC/ObjCException.h).
# swiftc não compila .m: gera o .o com clang e linka junto, expondo o header ao Swift.
OBJC_DIR="Sources/Core/ObjC"
OBJC_BUILD="$(mktemp -d)"
trap 'rm -rf "$OBJC_BUILD"' EXIT
OBJC_OBJS=()
for src in "$OBJC_DIR"/*.m; do
  obj="$OBJC_BUILD/$(basename "${src%.m}").o"
  xcrun clang -c "$src" -o "$obj" \
    -fobjc-arc -O2 \
    -target "$TARGET" \
    -isysroot "$(xcrun --show-sdk-path)"
  OBJC_OBJS+=("$obj")
done

# Coleta os .swift de todas as subpastas de Sources/ (App, Core, Features/...).
xcrun swiftc $(find Sources -name '*.swift') "${OBJC_OBJS[@]}" -o "$BIN" \
  -import-objc-header "$OBJC_DIR/ObjCException.h" \
  -swift-version 5 \
  -target "$TARGET" \
  -framework AppKit \
  -framework ScreenCaptureKit \
  -framework ApplicationServices \
  -framework AVFoundation \
  -framework Speech

echo "▶ Instalando bundle em $APP ..."
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv "$BIN" "$APP/Contents/MacOS/$BIN"
cp Info.plist "$APP/Contents/Info.plist"

# Config padrão do Karabiner versionada no toolkit (para restaurar em 1 clique).
if [ -f "Assets/karabiner-default.json" ]; then
  cp "Assets/karabiner-default.json" "$APP/Contents/Resources/karabiner-default.json"
fi

if [ -f "Assets/logo.png" ]; then
  echo "▶ Gerando ícones a partir de Assets/logo.png ..."
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/logo.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null 2>&1
    d=$((size * 2))
    sips -z "$d" "$d" Assets/logo.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null 2>&1
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$(dirname "$ICONSET")"

  # Ícone da barra de menus: recorta a margem transparente para o logo preencher o quadro
  # (fica visivelmente maior na barra). Usa Pillow se disponível; senão, resize simples.
  if python3 -c "import PIL" >/dev/null 2>&1; then
    python3 - "Assets/logo.png" "$APP/Contents/Resources/menubar.png" <<'PY'
import sys
from PIL import Image
src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGBA")
# Ignora o brilho/sombra fraca ao redor ao calcular o recorte.
mask = im.split()[3].point(lambda a: 255 if a > 40 else 0)
bbox = mask.getbbox()
if bbox:
    im = im.crop(bbox)
w, h = im.size
side = max(w, h)
canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
canvas.paste(im, ((side - w) // 2, (side - h) // 2))
canvas.resize((88, 88), Image.LANCZOS).save(dst)
PY
  else
    sips -z 44 44 Assets/logo.png --out "$APP/Contents/Resources/menubar.png" >/dev/null 2>&1
  fi
else
  echo "⚠ Assets/logo.png não encontrado — pulando ícones."
fi

echo "▶ Limpando atributos estendidos..."
xattr -cr "$APP"

echo "▶ Assinando — $SIGN_NOTE"
codesign --force --sign "$SIGN_ARG" "$APP"

echo "✅ Pronto: $APP"
echo "   Rode com: ./run.sh   (ou: open \"$APP\")"
