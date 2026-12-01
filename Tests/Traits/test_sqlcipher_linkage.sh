#!/bin/bash
#
# Builds a test setup, and checks that its binaries link SQLCipher, and
# never the system SQLite.
#
# Usage:
#   test_sqlcipher_linkage.sh package <directory> <scheme>   # SwiftPM and xcodebuild
#   test_sqlcipher_linkage.sh project <directory> <scheme>   # xcodebuild only
#   test_sqlcipher_linkage.sh check <products directory>     # Only check linkage
#
# The directory contains Package.swift (package), or Project.xcodeproj
# (project).

set -euo pipefail

KIND=$1
DIR=$(cd "$2" && pwd)
SCHEME=${3:-}
SWIFT=${SWIFT:-swift}
DERIVED_DATA="$DIR/.build/DerivedData"

fail() {
    echo "error: $*" >&2
    exit 1
}

# check_linkage <products directory>
#
# Fails if a Mach-O image in the directory links the system SQLite, or if
# no image links SQLCipher.
check_linkage() {
    local products=$1
    local sqlcipher_links=0
    local image
    [ -d "$products" ] || fail "missing products directory $products"
    while IFS= read -r -d '' image; do
        case "$(file -b "$image")" in
            *"Mach-O"*"object"*) continue ;;
            *"Mach-O"*) ;;
            *) continue ;;
        esac
        # Skip the first line of each architecture: the image itself.
        local links
        links=$(otool -L "$image" | grep -v ':$')
        if grep -q 'libsqlite3' <<< "$links"; then
            fail "$image links the system SQLite:"$'\n'"$links"
        fi
        if [ "$(basename "$image")" != "SQLCipher" ] && grep -q 'SQLCipher.framework' <<< "$links"; then
            sqlcipher_links=$((sqlcipher_links + 1))
        fi
    done < <(find -H "$products" -type f -not -path '*.dSYM/*' -not -path '*.swiftmodule/*' -print0)
    [ "$sqlcipher_links" -gt 0 ] || fail "no image links SQLCipher in $products"
    echo "OK: $products links SQLCipher, and not the system SQLite"
}

# swift_build <configuration>
swift_build() {
    local configuration=$1
    echo "=== $SCHEME: swift build -c $configuration"
    (cd "$DIR" && "$SWIFT" build -c "$configuration")
    check_linkage "$(cd "$DIR" && "$SWIFT" build -c "$configuration" --show-bin-path)"
}

# xcode_build <configuration> <destination> <products subdirectory>
xcode_build() {
    local configuration=$1 destination=$2 subdirectory=$3
    echo "=== $SCHEME: xcodebuild $configuration $destination"
    local location
    case "$KIND" in
        package) location=() ;;
        project) location=(-project "$DIR/Project.xcodeproj") ;;
    esac
    (cd "$DIR" && xcodebuild build \
        ${location[@]+"${location[@]}"} \
        -scheme "$SCHEME" \
        -configuration "$configuration" \
        -destination "$destination" \
        -derivedDataPath "$DERIVED_DATA" \
        CODE_SIGNING_ALLOWED=NO \
        -quiet)
    check_linkage "$DERIVED_DATA/Build/Products/$subdirectory"
}

if [ "$KIND" = check ]; then
    check_linkage "$DIR"
    exit 0
fi

rm -rf "$DIR/.build"

case "$KIND" in
    package)
        swift_build debug
        swift_build release
        ;;
    project) ;;
    *) fail "unknown kind $KIND" ;;
esac

xcode_build Debug "generic/platform=macOS" Debug
xcode_build Release "generic/platform=macOS" Release
xcode_build Debug "generic/platform=iOS Simulator" Debug-iphonesimulator
xcode_build Release "generic/platform=iOS" Release-iphoneos
