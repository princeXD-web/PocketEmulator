#!/bin/bash
set -euo pipefail

IPA_PATH="${1:?Usage: collect-qemu-frameworks.sh QEMU-iOS-TCI-distribution.ipa destination-frameworks}"
DESTINATION="${2:?Usage: collect-qemu-frameworks.sh QEMU-iOS-TCI-distribution.ipa destination-frameworks}"
ARCHIVE_FRAMEWORKS="Payload/UTM SE.app/Frameworks"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

mkdir -p "$DESTINATION"
QUEUE=("qemu-aarch64-softmmu.framework")
declare -A SEEN

while (("${#QUEUE[@]}" > 0)); do
    FRAMEWORK="${QUEUE[0]}"
    QUEUE=("${QUEUE[@]:1}")

    [[ -n "${SEEN[$FRAMEWORK]:-}" ]] && continue
    SEEN["$FRAMEWORK"]=1

    echo "Collecting QEMU runtime dependency: $FRAMEWORK"
    unzip -oq "$IPA_PATH" "$ARCHIVE_FRAMEWORKS/$FRAMEWORK/*" -d "$TEMP_DIR"

    SOURCE_FRAMEWORK="$TEMP_DIR/$ARCHIVE_FRAMEWORKS/$FRAMEWORK"
    [[ -d "$SOURCE_FRAMEWORK" ]] || {
        echo "Missing QEMU framework: $FRAMEWORK" >&2
        exit 1
    }

    EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$SOURCE_FRAMEWORK/Info.plist")"
    BINARY="$SOURCE_FRAMEWORK/$EXECUTABLE"
    [[ -f "$BINARY" ]] || {
        echo "Missing framework executable: $BINARY" >&2
        exit 1
    }

    while IFS= read -r DEPENDENCY; do
        [[ "$DEPENDENCY" == @rpath/* ]] || continue
        RELATIVE_PATH="${DEPENDENCY#@rpath/}"
        DEPENDENCY_NAME="${RELATIVE_PATH%%/*}"
        if [[ "$DEPENDENCY_NAME" == *.framework && -z "${SEEN[$DEPENDENCY_NAME]:-}" ]]; then
            QUEUE+=("$DEPENDENCY_NAME")
        fi
    done < <(otool -L "$BINARY" | awk 'NR > 1 { gsub(/^[[:space:]]+/, ""); print $1 }')

    if [[ ! -d "$DESTINATION/$FRAMEWORK" ]]; then
        ditto "$SOURCE_FRAMEWORK" "$DESTINATION/$FRAMEWORK"
    fi
done

QEMU_BINARY="$DESTINATION/qemu-aarch64-softmmu.framework/qemu-aarch64-softmmu"
test -x "$QEMU_BINARY"
nm -g "$QEMU_BINARY" | grep -q '_qemu_init'
nm -g "$QEMU_BINARY" | grep -q '_qemu_main_loop'
nm -g "$QEMU_BINARY" | grep -q '_qemu_cleanup'
echo "QEMU ARM64 TCI runtime and dependencies verified."
