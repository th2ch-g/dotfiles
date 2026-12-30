#!/bin/bash
set -e

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

VERSION="1.7.4"
BIN=${BIN:-$HOME/works/bin}
if [[ "${1:-}" == --check-update || "${1:-}" == --update-only ]]; then
    [[ -d "$TOOLS" ]] || exit 1
    cd "$TOOLS"
    [[ -L "$BIN/pass" && -x "$BIN/pass" ]] || exit 1
    target=$(readlink "$BIN/pass")
    [[ "$target" == "$PWD"/password-store-*/bin/pass ]] || exit 1
    current=${target#"$PWD"/password-store-}
    older_version "${current%/bin/pass}" "$VERSION" || exit 1
    [[ "$1" != --check-update ]] || exit 0
fi
URL="https://git.zx2c4.com/password-store/snapshot/password-store-${VERSION}.tar.xz"
PREFIX="${PWD}/password-store-${VERSION}"

[ -d "password-store-${VERSION}" ] && {
    if [[ "${1:-}" == --update-only ]]; then
        [[ -x "$PREFIX/bin/pass" ]] && ensure_bin "$PREFIX/bin/pass" || exit 1
        exit 0
    fi
    print_info "password-store-${VERSION} already present, skipping"
    exit 0
}

curl -fLO "$URL"
tar Jxfv password-store-${VERSION}.tar.xz
rm -rf password-store-${VERSION}.tar.xz
cd password-store-${VERSION}

sed -i.bak "s#PREFIX ?= /usr#PREFIX ?= ${PREFIX}#g" Makefile && rm -f Makefile.bak

make install

for f in "$PREFIX"/bin/*; do
    ensure_bin "$f"
done

print_info "password-store install done"
