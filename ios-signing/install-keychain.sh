#!/bin/sh
#MISE description="Create the temporary signing keychain and import the distribution certificate"
# iOS アプリの配信で署名に使う一時 keychain を作り、配布用の証明書を入れて、ユーザーの keychain の検索リストの先頭に置く。
# 呼び出し側は次の環境変数を渡し、配信の後に remove-keychain.sh で消す。
# - KEYCHAIN_NAME: アプリごとの keychain の名前 (例 <app>.build.keychain)。同じ Mac で別のアプリの配信が並行しても
#   互いの keychain を消さないよう、アプリごとに変える
# - DIST_CERT_P12: 配布用の証明書と秘密鍵の .p12 を base64 にしたもの
# - DIST_CERT_PASSWORD: その .p12 のパスワード
set -eu
: "${KEYCHAIN_NAME:?not set (name of the temporary signing keychain, e.g. <app>.build.keychain)}"
: "${DIST_CERT_P12:?not set (base64-encoded .p12 of the distribution certificate)}"
: "${DIST_CERT_PASSWORD:?not set (password of the distribution certificate .p12)}"

# 検索リストはユーザーで 1 つで、keychain の作成・削除と検索リストの設定がそれを書き換える。同じ Mac で並行する別のアプリの
# 配信と上書きし合って keychain が外れないよう、remove-keychain.sh と同じロックの中で全体を動かし直す
lock=/tmp/dope-corp-keychain-search-list.lock
if [ "${DOPE_CORP_KEYCHAIN_LOCKED:-}" != 1 ]; then
  export DOPE_CORP_KEYCHAIN_LOCKED=1
  exec lockf -k "$lock" /bin/sh "$0"
fi

# 配信の間だけ使い、毎回作り直す keychain なので、パスワードは秘密にしない
keychain_password=build
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
p12="$tmpdir/dist_cert.p12"
printf '%s' "$DIST_CERT_P12" | base64 --decode > "$p12"

security delete-keychain "$KEYCHAIN_NAME" 2>/dev/null || true
security create-keychain -p "$keychain_password" "$KEYCHAIN_NAME"
security set-keychain-settings -lut 3600 "$KEYCHAIN_NAME"
security unlock-keychain -p "$keychain_password" "$KEYCHAIN_NAME"
security import "$p12" -k "$KEYCHAIN_NAME" -P "$DIST_CERT_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$KEYCHAIN_NAME"

# 取得に失敗したまま検索リストを新しい keychain だけで上書きしないよう、取得は pipe の外で行い set -e で止める
keychains=$(security list-keychains -d user)
# 出力は 1 行に 1 つの引用符付きのパス。空白を含むパスも 1 つの引数のまま残し、この keychain だけを除いて後ろに並べる
set --
while IFS= read -r line; do
  path=${line#*\"}
  path=${path%\"}
  case $path in
    '' | */"$KEYCHAIN_NAME" | */"$KEYCHAIN_NAME-db") ;;
    *) set -- "$@" "$path" ;;
  esac
done <<EOF
$keychains
EOF
security list-keychains -d user -s "$KEYCHAIN_NAME" "$@"
