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
    DEPENDENCY="${QUEUE[0]}"
    QUEUE=("${QUEUE[@]:1}")

    [[ -n "${SEEN[$DEPENDENCY]:-}" ]] && continue
    SEEN["$DEPENDENCY"]=1

    case "$DEPENDENCY" in
        *.framework)
            unzip -oq "$IPA_PATH" "$ARCHIVE_FRAMEWORKS/$DEPENDENCY/*" -d "$TEMP_DIR"
            SOURCE="$TEMP_DIR/$ARCHIVE_FRAMEWORKS/$DEPENDENCY"
            [[ -d "$SOURCE" ]] || { echo "Missing QEMU framework: $DEPENDENCY" >&2; exit 1; }
            EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$SOURCE/Info.plist")"
            BINARY="$SOURCE/$EXECUTABLE"
            DEST="$DESTINATION/$DEPENDENCY"
            ;;
        *.dylib)
            unzip -oq "$IPA_PATH" "$ARCHIVE_FRAMEWORKS/$DEPENDENCY" -d "$TEMP_DIR"
            SOURCE="$TEMP_DIR/$ARCHIVE_FRAMEWORKS/$DEPENDENCY"
            [[ -f "$SOURCE" ]] || { echo "Missing QEMU dependency: $DEPENDENCY" >&2; exit 1; }
            BINARY="$SOURCE"
            DEST="$DESTINATION/$DEPENDENCY"
            ;;
        *)
            continue
            ;;
    esac

    [[ -f "$BINARY" ]] || { echo "Missing executable for $DEPENDENCY: $BINARY" >&2; exit 1; }

    while IFS= read -r LINKED; do
        [[ "$LINKED" == @rpath/* ]] || continue
        RELATIVE="${LINKED#@rpath/}"
        NAME="${RELATIVE%%/*}"
        case "$NAME" in
            *.framework|*.dylib)
                if [[ -z "${SEEN[$NAME]:-}" ]]; then QUEUE+=("$NAME"); fi
                ;;
        esac
    done < <(otool -L "$BINARY" | awk 'NR > 1 { gsub(/^[[:space:]]+/, ""); print $1 }')

    if [[ ! -e "$DEST" ]]; then
        ditto "$SOURCE" "$DEST"
    fi
done

QEMU_BINARY="$DESTINATION/qemu-aarch64-softmmu.framework/qemu-aarch64-softmmu"
test -x "$QEMU_BINARY"
nm -g "$QEMU_BINARY" > "$TEMP_DIR/qemu-symbols.txt"
grep -q '_qemu_init' "$TEMP_DIR/qemu-symbols.txt"
grep -q '_qemu_main_loop' "$TEMP_DIR/qemu-symbols.txt"
grep -q '_qemu_cleanup' "$TEMP_DIR/qemu-symbols.txt"
echo "QEMU ARM64 TCI runtime, exported entry points and linked dependencies verified."
