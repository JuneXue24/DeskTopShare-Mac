#!/bin/zsh
set -eu
cd "${0:A:h}"
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp/}deskshare-test.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 Source/Protocol.swift Tests/main.swift -o "$TEST_DIR/tests" -framework ImageIO
"$TEST_DIR/tests"
