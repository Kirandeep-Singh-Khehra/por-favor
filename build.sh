#!/bin/bash

set -e

SOURCE_DIR="$(dirname "$(realpath $0)")"
BUILD_DIR="${SOURCE_DIR}/bin"
INSTALL_PATH="/usr/local/bin"

_clean() {
    local -
    set -ex
    rm -rf "${BUILD_DIR}"
}

_build() {
    local -
    set -ex
    mkdir -p "${BUILD_DIR}"
    go build -o "${BUILD_DIR}"/por-favor "${SOURCE_DIR}"/cmd/por-favor.go
    cp -r "${SOURCE_DIR}"/scripts/ "$BUILD_DIR"
}

_install() {
    local -
    set -ex
    sudo install \
        -o porfavor-run \
        -g docker \
        -m 6755 \
        "${BUILD_DIR}"/por-favor \
        "${INSTALL_PATH}"/por-favor

    ls -la "${INSTALL_PATH}"/por-favor

    cp "${SOURCE_DIR}"/policy.star /var/lib/porfavor-policy.star
    chmod 444 /var/lib/porfavor-policy.star

    cp "${SOURCE_DIR}"/scripts/* "${INSTALL_PATH}"

    mkdir -p /var/lib/por-favor/bin/
    cp -r "${SOURCE_DIR}"/internal/scripts/* "/var/lib/por-favor/bin/"
}

if [ $# == 0 ]; then
    echo "Nothing to do"
fi

while [ $# -gt 0 ]; do
    case "$1" in
        build) _build ;;
        install) _install ;;
        clean) _clean ;;
        *) echo "Invalid arg"; exit 1 ;;
    esac
    shift
done
