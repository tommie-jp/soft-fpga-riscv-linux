#!/usr/bin/env bash
# sync-la.sh : web/la/*.js を soft-FPGA の js/ から写し直す (Logic Analyzer のライブラリ)
#
#   scripts/sync-la.sh            web/la/SOURCE.txt に書いた版の物を写す
#   scripts/sync-la.sh <版>       soft-FPGA の <版> (コミット・ブランチ・タグ。main も可) を写し、
#                                 SOURCE.txt をその版のコミットに書き換える
#   scripts/sync-la.sh --check    web/la/*.js が SOURCE.txt の版と同じかを確かめる (違えば 1 で終わる)。
#                                 soft-FPGA の main が先に進んでいれば、そう知らせる (それでは失敗にしない)
#
# 写した物は手を入れない。各ファイルの 1 行目に出どころ (版と日付) を書き足すだけ。
# 新しい版を写したら、la/ を呼ぶ所 (web/core/index.html・regs-panel.js) が変わらず動くかを確かめる。
set -euo pipefail

REPO=tommie-jp/soft-fpga
FILES="rtlscope-la.js sft-la-toolbar.js sft-trigger-presets.js sft-la-ctrl.js sft-la-glue.js"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
LA="$HERE/web/la"
SOURCE="$LA/SOURCE.txt"

# SOURCE.txt の版 (# で始まらない最後の行)
pinned() { grep -v '^#' "$SOURCE" | grep -v '^[[:space:]]*$' | tail -1; }

# 版の名前 (ブランチなど) をコミットの SHA と日付 (YYYY-MM-DD) にする。出力は "<sha> <日付>"
resolve() {
  curl -fsSL "https://api.github.com/repos/$REPO/commits/$1" |
    python3 -I -c 'import json, sys; c = json.load(sys.stdin); print(c["sha"], c["commit"]["committer"]["date"][:10])'
}

fetch() {  # fetch <sha> <ファイル名>
  curl -fsSL "https://raw.githubusercontent.com/$REPO/$1/js/$2"
}

header() {  # header <sha> <日付> <ファイル名>
  echo "// 元: soft-FPGA (https://github.com/$REPO) の js/$3 (soft-FPGA ${1:0:7}、$2)。手を入れずに写した (scripts/sync-la.sh)"
}

if [ "${1-}" = "--check" ]; then
  SHA="$(pinned)"
  bad=0
  for f in $FILES; do
    if fetch "$SHA" "$f" | cmp -s - <(tail -n +2 "$LA/$f"); then
      echo "sync-la: 同じ    $f"
    else
      echo "sync-la: 違う    $f (soft-FPGA ${SHA:0:7} の js/$f と違う)" >&2
      bad=1
    fi
  done
  MAIN="$(resolve main)"; MAIN="${MAIN%% *}"
  if [ "$MAIN" != "$SHA" ]; then
    echo "sync-la: soft-FPGA の main (${MAIN:0:7}) は写した版 (${SHA:0:7}) より新しい。写し直すなら scripts/sync-la.sh main"
  fi
  exit "$bad"
fi

REF="${1:-$(pinned)}"
OUT="$(resolve "$REF")"
SHA="${OUT%% *}" DATE="${OUT#* }"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# 全部そろってから置き換える (途中で取れなかったら何も変えない)
for f in $FILES; do
  { header "$SHA" "$DATE" "$f"; fetch "$SHA" "$f"; } > "$TMP/$f"
done
for f in $FILES; do cp "$TMP/$f" "$LA/$f"; done
{
  echo "# web/la/*.js の出どころ: https://github.com/$REPO の js/ のこの版 ($DATE)"
  echo "# scripts/sync-la.sh が書く。手で書き換えない"
  echo "$SHA"
} > "$SOURCE"
echo "sync-la: soft-FPGA ${SHA:0:7} ($DATE) の物を web/la/ に写した"
