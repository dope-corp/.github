#!/bin/sh
#MISE description="Delete the temporary signing keychain created by install-keychain.sh"
# 呼び出し側は install-keychain.sh と同じ KEYCHAIN_NAME を環境変数で渡す。
set -eu
: "${KEYCHAIN_NAME:?not set (name of the temporary signing keychain, e.g. <app>.build.keychain)}"

# delete-keychain も検索リストを書き換えるので、install-keychain.sh と同じロックの中で動かし直す
lock=/tmp/dope-corp-keychain-search-list.lock
if [ "${DOPE_CORP_KEYCHAIN_LOCKED:-}" != 1 ]; then
  export DOPE_CORP_KEYCHAIN_LOCKED=1
  exec lockf -k "$lock" /bin/sh "$0"
fi

# install-keychain.sh が keychain を作る前に失敗すると keychain は無いので、あるときだけ消す。
# 消せなければ配布用の鍵が残るので失敗させる
if [ -e "$HOME/Library/Keychains/$KEYCHAIN_NAME-db" ]; then
  security delete-keychain "$KEYCHAIN_NAME"
fi
