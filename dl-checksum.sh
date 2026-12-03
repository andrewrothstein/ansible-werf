#!/usr/bin/env sh
set -e
TUF=https://tuf.werf.io
MIRROR=${TUF}/targets/releases
APP=werf

command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# TUF targets metadata: publishes the sha512 of every release binary
TARGETS="${TMP}/targets.json"
curl -fsSL --proto '=https' --tlsv1.2 -o "$TARGETS" "${TUF}/targets.json"

dl()
{
    ver=$1
    os=$2
    arch=$3
    dotexe=${4:-}
    platform="${os}-${arch}"

    # https://tuf.werf.io/targets/releases/2.2.0/linux-amd64/bin/werf
    # https://tuf.werf.io/targets/releases/2.2.0/windows-amd64/bin/werf.exe
    target="releases/${ver}/${platform}/bin/${APP}${dotexe}"
    url="${MIRROR}/${ver}/${platform}/bin/${APP}${dotexe}"
    lfile="${TMP}/${APP}-${ver}-${platform}${dotexe}"

    want512=$(jq -r --arg t "$target" '.signed.targets[$t].hashes.sha512 // empty' "$TARGETS")
    if ! printf '%s' "$want512" | grep -Eq '^[0-9a-f]{128}$'; then
        echo "no sha512 for ${target} in ${TUF}/targets.json" >&2
        exit 1
    fi

    curl -fsSL --proto '=https' --tlsv1.2 -o "$lfile" "$url"

    got512=$(sha512sum "$lfile" | awk '{print $1}')
    if [ "$got512" != "$want512" ]; then
        echo "sha512 mismatch for ${url}: got ${got512}, ${TUF}/targets.json says ${want512}" >&2
        exit 1
    fi
    sum=$(sha256sum "$lfile" | awk '{print $1}')
    rm -f "$lfile"
    if ! printf '%s' "$sum" | grep -Eq '^[0-9a-f]{64}$'; then
        echo "no valid sha256 for ${url}" >&2
        exit 1
    fi

    printf "    # %s\n" "$url"
    printf "    %s: sha256:%s\n" "$platform" "$sum"
}

dlver () {
    ver=$1
    printf "  '%s':\n" "$ver"
    dl "$ver" darwin amd64
    dl "$ver" darwin arm64
    dl "$ver" linux amd64
    dl "$ver" linux arm64
    dl "$ver" windows amd64 .exe
}

for v in "${@:-3.14.0}"; do
    dlver "$v"
done
