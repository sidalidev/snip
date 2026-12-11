#!/bin/sh
# Installs the latest Snip on this Mac (macOS 14 or later):
#   curl -fsSL https://raw.githubusercontent.com/sidalidev/snip/main/get.sh | sh
# It downloads the release zip and its signature from GitHub, checks the Ed25519 signature
# against the key below (the same one the app uses for updates), then installs and opens Snip.
set -eu

PUBLIC_KEY="oWd54ZuPJ3/CKetOH4JmlzVUOaFws5psrhffoVf3u8Y="
API="https://api.github.com/repos/sidalidev/snip/releases/latest"

[ "$(uname -s)" = "Darwin" ] || { echo "Snip runs on macOS only."; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Looking for the latest Snip..."
JSON="$(curl -fsSL "$API")"
ZIP_URL="$(printf '%s' "$JSON" | grep -o '"browser_download_url": *"[^"]*Snip-[0-9.]*\.zip"' | head -n 1 | sed 's/.*"\(https[^"]*\)"/\1/')"
[ -n "$ZIP_URL" ] || { echo "No release found. Try again later."; exit 1; }
case "$ZIP_URL" in https://github.com/sidalidev/snip/releases/download/*) ;; *) echo "Unexpected download address: $ZIP_URL"; exit 1;; esac
VERSION="$(basename "$ZIP_URL" .zip | sed 's/^Snip-//')"

echo "Downloading Snip $VERSION..."
curl -fsSL --proto '=https' "$ZIP_URL" -o "$TMP/Snip.zip"
curl -fsSL --proto '=https' "$ZIP_URL.sig" -o "$TMP/Snip.zip.sig"

echo "Checking the signature..."
if command -v node >/dev/null 2>&1; then
  ZIP="$TMP/Snip.zip" SIG="$TMP/Snip.zip.sig" PUB="$PUBLIC_KEY" node -e '
    const c = require("crypto"), f = require("fs");
    const der = Buffer.concat([Buffer.from("302a300506032b6570032100", "hex"), Buffer.from(process.env.PUB, "base64")]);
    const key = c.createPublicKey({ key: der, format: "der", type: "spki" });
    const ok = c.verify(null, f.readFileSync(process.env.ZIP), key, Buffer.from(f.readFileSync(process.env.SIG, "utf8").trim(), "base64"));
    process.exit(ok ? 0 : 1);
  ' || { echo "The signature doesn't match. Nothing was installed."; exit 1; }
else
  cat > "$TMP/verify.swift" <<'SWIFT'
import CryptoKit
import Foundation
let a = CommandLine.arguments
let zip = try! Data(contentsOf: URL(fileURLWithPath: a[1]))
let sig = Data(base64Encoded: try! String(contentsOfFile: a[2], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)) ?? Data()
let key = try! Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: a[3])!)
exit(key.isValidSignature(sig, for: zip) ? 0 : 1)
SWIFT
  command -v swift >/dev/null 2>&1 || { echo "Checking the signature needs node or the Xcode command line tools (xcode-select --install)."; exit 1; }
  swift "$TMP/verify.swift" "$TMP/Snip.zip" "$TMP/Snip.zip.sig" "$PUBLIC_KEY" \
    || { echo "The signature doesn't match. Nothing was installed."; exit 1; }
fi

mkdir -p "$TMP/app"
ditto -x -k "$TMP/Snip.zip" "$TMP/app"
[ -d "$TMP/app/Snip.app" ] || { echo "The download doesn't contain Snip.app. Nothing was installed."; exit 1; }

DEST="/Applications"
[ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
osascript -e 'quit app id "dev.sidali.snip"' >/dev/null 2>&1 || true
rm -rf "$DEST/Snip.app"
ditto "$TMP/app/Snip.app" "$DEST/Snip.app"

echo "Snip $VERSION is installed in $DEST. Opening it."
open "$DEST/Snip.app"
