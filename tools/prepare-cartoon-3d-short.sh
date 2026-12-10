#!/bin/bash
# Готовит рабочую папку для скилла cartoon-3d-short в облаке (Linux, без видеокарты).
# Запуск:  bash tools/prepare-cartoon-3d-short.sh [папка]   (по умолчанию work/cartoon-3d-short)
# Проверено 2026-12-10: сборка и кадр-проверка проходят, озвучка Kokoro работает.
set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$REPO/.claude/skills/cartoon-3d-short"
[ -d "$SKILL" ] || SKILL="$HOME/.claude/skills/cartoon-3d-short"
T="$SKILL/templates"
P="${1:-$REPO/work/cartoon-3d-short}"

# 1. Remotion-проект из шаблона скилла (src/videos/bridge, scripts, audio)
mkdir -p "$P/src/videos/bridge" "$P/scripts" "$P/audio" "$P/public/bridge/kenney" "$P/out" "$P/voice"
cp --update=none "$T"/bridge/* "$P/src/videos/bridge/"
cp --update=none "$T"/scripts/* "$P/scripts/"
cp --update=none "$T"/audio/* "$P/audio/"
cp --update=none "$T/SCRIPT_example.md" "$P/"
cd "$P"

# Облачные правки (сам скилл не трогаем):
#  - bridge-stills.mjs: тип WebGL через REMOTION_GL (без видеокарты нужен swangle)
#  - bridge_merge.py: ROOT = эта папка
sed -i 's/const chromiumOptions = { gl: "angle" };/const chromiumOptions = { gl: process.env.REMOTION_GL || "angle" };/' scripts/bridge-stills.mjs
sed -i 's|ROOT = os.path.expanduser("your Remotion project")|ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))|' scripts/bridge_merge.py

[ -f package.json ] || cat > package.json <<'EOF'
{ "name": "cartoon-3d-short", "private": true, "type": "module",
  "scripts": { "studio": "remotion studio src/index.ts" } }
EOF
[ -f tsconfig.json ] || cat > tsconfig.json <<'EOF'
{ "compilerOptions": { "target": "ES2020", "module": "ESNext", "moduleResolution": "bundler", "jsx": "react-jsx",
  "strict": false, "skipLibCheck": true, "esModuleInterop": true, "lib": ["DOM","ES2020"], "noEmit": true }, "include": ["src"] }
EOF
[ -f src/index.ts ] || cat > src/index.ts <<'EOF'
import { registerRoot } from "remotion";
import { Root } from "./Root";
registerRoot(Root);
EOF
[ -f src/Root.tsx ] || cat > src/Root.tsx <<'EOF'
import React from "react";
import { Composition } from "remotion";
import { BridgeShort, BRIDGE_FRAMES } from "./videos/bridge/Bridge";

// Новый ролик: скопируй src/videos/bridge в src/videos/<имя> и добавь сюда ещё одну <Composition>.
export const Root: React.FC = () => (
  <>
    <Composition id="BridgeShort" component={BridgeShort} durationInFrames={BRIDGE_FRAMES} fps={30} width={1080} height={1920} />
  </>
);
EOF

# 2. Точные версии, на которых сделан шаблон (новее — кадры выходят пустыми)
npm i --no-audit --no-fund --save-exact \
  remotion@4.0.290 @remotion/cli@4.0.290 @remotion/bundler@4.0.290 @remotion/renderer@4.0.290 @remotion/three@4.0.290 \
  three@0.175.0 @react-three/fiber@9.1.2 @react-three/postprocessing@3.0.4 postprocessing@6.37.2 \
  react@19.1.0 react-dom@19.1.0
npm i -D --no-audit --no-fund --save-exact typescript@5.8.3 @types/react@19.1.8 @types/three@0.175.0

# 3. Звук и бесплатная озвучка (Kokoro + faster-whisper)
PIP="kokoro-onnx faster-whisper soundfile numpy scipy av<16"
python3 -m pip install -q $PIP 2>/dev/null || python3 -m pip install -q --break-system-packages $PIP
mkdir -p "$HOME/kokoro-models"
for f in kokoro-v1.0.onnx voices-v1.0.bin; do
  [ -s "$HOME/kokoro-models/$f" ] || curl -sSL -o "$HOME/kokoro-models/$f" \
    "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/$f"
done

# 4. Kenney-модели (деревья, лавки): сайт kenney.nl из облака закрыт.
#    Без них всё работает (деревья рисуются запасными), но если положить .glb в public/bridge/kenney/ — подхватятся.
echo "Kenney-моделей: $(ls public/bridge/kenney 2>/dev/null | wc -l) из 26 (необязательно)"

# 5. Проверочный кадр
export REMOTION_TMP="${REMOTION_TMP:-$HOME/remotion-tmp}" REMOTION_GL="${REMOTION_GL:-swangle}"
[ -x /usr/bin/google-chrome ] && export CHROME_PATH="${CHROME_PATH:-/usr/bin/google-chrome}"
node scripts/bridge-stills.mjs out/check_ 900 0.5 2>&1 | grep -E "^still|Error" || true
if [ "$(stat -c %s out/check_900.jpg 2>/dev/null || echo 0)" -gt 50000 ]; then
  echo "ГОТОВО: $P (проверочный кадр out/check_900.jpg)"
else
  echo "ВНИМАНИЕ: проверочный кадр пустой или не создан"; exit 1
fi
