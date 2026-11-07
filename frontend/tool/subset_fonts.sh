#!/usr/bin/env bash
# 번들 폰트를 앱에 필요한 글자만 남겨 줄인다 (파일당 6MB → 0.5MB)
# 남기는 글자: KS X 1001 한글 2,350자 + lib에 쓰인 한글 + 영문·숫자·문장부호
# 빠진 글자는 기기 글꼴로 대체되어 보인다.
#
# 원본(전체 글자) 폰트를 폴더에 넣고 실행한다:
#   bash tool/subset_fonts.sh <원본 폰트 폴더>
# 원본은 이 스크립트를 넣기 전 커밋의 assets/fonts에도 있다.
set -euo pipefail

src="${1:?원본 폰트 폴더를 지정해주세요}"
flutter_root="$(dirname "$(dirname "$(command -v flutter)")")"
subset="$(find "$flutter_root/bin/cache/artifacts/engine" -name 'font-subset*' | head -1)"
codes="$(mktemp)"
perl tool/font_codepoints.pl $(find lib -name '*.dart') > "$codes"

for weight in Regular Bold Black; do
  list="$(mktemp)"
  cp "$codes" "$list"
  while true; do
    # font-subset은 폰트에 없는 글자를 만나면 멈추므로, 그 글자를 빼고 다시 돈다
    out="$("$subset" "assets/fonts/NotoSansKR-$weight.ttf" "$src/NotoSansKR-$weight.ttf" < "$list" 2>&1 || true)"
    missing="$(echo "$out" | grep -o 'Codepoint 0x[0-9A-Fa-f]*' | cut -d' ' -f2 || true)"
    [ -z "$missing" ] && break
    sed -i "s/\b$missing\b //" "$list"
  done
  echo "$weight: $out"
done
