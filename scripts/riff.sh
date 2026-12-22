#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
action=${1:-help}
export PATH="$HOME/.local/bin:$PATH"
env_file="${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
if [[ -f "$env_file" ]]; then source "$env_file"; fi
# Works on native Ubuntu and WSL without mounting the AppImage.
export APPIMAGE_EXTRACT_AND_RUN=1

check_swift() {
    command -v swift >/dev/null && swift --version | grep -E 'Swift version 6\.4([. ]|$)' >/dev/null
}

doctor() {
    if [[ -r /etc/os-release ]]; then
        (source /etc/os-release; echo "${PRETTY_NAME:-Linux}")
    fi
    uname -m
    df -h "$HOME" .
    for tool in swift swiftc xtool usbmuxd idevice_id idevicepair; do
        command -v "$tool" || echo "Missing: $tool"
    done
    if command -v swift >/dev/null; then
        swift --version || echo "Swift did not start."
        swift sdk list || echo "Could not list Swift SDKs."
    fi
    if command -v xtool >/dev/null; then
        xtool --help >/dev/null || echo "xtool did not start."
    fi
    if command -v idevice_id >/dev/null; then
        if ids=$(idevice_id -l); then
            echo "USB devices detected: $(printf '%s\n' "$ids" | grep -c . || true)"
        else
            echo "Could not query USB devices. Check usbmuxd."
        fi
    fi
}

install_tools() (
    set -e
    case "$(uname -m)" in
        x86_64) digest=1db531d39dcc96e18d7365b990f4803b896b20bbb5c2b4c9aac4da860460f26d ;;
        aarch64) digest=81075219339d1dc766dee6f1317bfd2713db6c2ea1642bf6e26943491a0f7616 ;;
        *) echo "Unsupported architecture." >&2; exit 1 ;;
    esac
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/xtool" "$tmp/swiftly" "$tmp/swiftly.tar.gz"; rmdir "$tmp" || true' EXIT
    sudo apt-get update
    sudo apt-get install -y curl ca-certificates gnupg2 libcurl4-openssl-dev \
        libsqlite3-dev libxml2-dev libedit-dev libncurses-dev libpython3-dev \
        libz3-dev pkg-config tzdata zlib1g-dev binutils build-essential \
        usbmuxd libimobiledevice-utils procps
    if ! check_swift; then
        if ! command -v swiftly >/dev/null; then
            curl -fL "https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz" -o "$tmp/swiftly.tar.gz"
            tar -xzf "$tmp/swiftly.tar.gz" -C "$tmp"
            "$tmp/swiftly" init --skip-install --quiet-shell-followup
            source "$env_file"
        fi
        swiftly install 6.4 --use
        hash -r
        check_swift || { echo 'Select Swift 6.4 with swiftly and run Setup again.' >&2; exit 1; }
    fi
    swift --version
    curl -fL "https://github.com/xtool-org/xtool/releases/download/1.26.0/xtool-$(uname -m).AppImage" -o "$tmp/xtool"
    echo "$digest  $tmp/xtool" | sha256sum -c -
    install -Dm755 "$tmp/xtool" "$HOME/.local/bin/xtool"
    hash -r
    xtool --help >/dev/null
)

configure() {
    command -v xtool >/dev/null || { echo 'Run tools first.' >&2; exit 1; }
    echo 'Use your Apple account in xtool. Have the Linux path to Xcode 27.1.xip ready.'
    xtool setup
    swift sdk list
}

test_library() (
    set -e
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/check"; rmdir "$tmp" || true' EXIT
    swiftc -swift-version 5 Sources/Riff/Library.swift Tests/main.swift -o "$tmp/check"
    "$tmp/check"
)

case "$action" in
    doctor) doctor; exit ;;
    tools) install_tools; exit ;;
    configure) configure; exit ;;
    setup)
        install_tools
        if [[ -f "$env_file" ]]; then source "$env_file"; fi
        hash -r
        configure
        exit ;;
    test) test_library; exit ;;
    build|xcode|devices|install) ;;
    *) echo "Usage: bash scripts/riff.sh {doctor|tools|configure|setup|test|build|xcode|devices|install}"; exit 2 ;;
esac
command -v xtool >/dev/null || { echo 'Run Setup first.' >&2; exit 1; }
case "$action" in
    devices|install)
        if ! pgrep -x usbmuxd >/dev/null; then sudo usbmuxd; fi
        if [[ "$action" == devices ]]; then xtool devices --usb --no-wait; exit; fi
        mapfile -t phones < <(idevice_id -l | sed '/^$/d')
        if [[ ${#phones[@]} != 1 ]]; then
            echo 'Connect exactly one unlocked iPhone to Ubuntu by USB. See README.md.' >&2
            exit 1
        fi
        idevicepair -u "${phones[0]}" validate || idevicepair -u "${phones[0]}" pair
        ;;
esac
test_library
case "$action" in
    build) xtool dev build --ipa ;;
    xcode) xtool dev generate-xcode-project ;;
    install) xtool dev run --usb --udid "${phones[0]}" ;;
esac
