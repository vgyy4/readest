#!/bin/bash
# Decrypts the text printed by the "Print build settings (encrypted)" workflow and saves it as
# ~/.readest-ios-build.env for build-ios.command. Copy the block from the GitHub log first
# (the line between the BEGIN/END markers), then double-click this.
set -euo pipefail
OUT="$HOME/.readest-ios-build.env"
[ "$(uname)" = "Darwin" ] || { echo "Run this on your Mac."; exit 1; }
trap 'if [ -t 0 ]; then read -r -p "Press Enter to close. " _ || true; fi' EXIT
BLOB="$(pbpaste | grep -v -e 'READEST SETTINGS' | tr -d '[:space:]')"
[ -n "$BLOB" ] || { echo "Your clipboard is empty. Copy the encrypted text from the workflow log first."; exit 1; }
read -r -s -p "Passphrase (hidden): " PASS; echo
umask 077
if ! printf '%s' "$BLOB" | PASS="$PASS" openssl enc -d -aes-256-cbc -md sha256 -pass env:PASS -a -A > "$OUT.tmp" 2>/dev/null; then
  rm -f "$OUT.tmp"; echo "Could not decrypt: wrong passphrase, or the text was copied incompletely."; exit 1
fi
mv "$OUT.tmp" "$OUT"; chmod 600 "$OUT"
echo "Saved to $OUT. Set (values hidden):"
while IFS='=' read -r k v; do [ -n "$k" ] && { [ -n "$v" ] && [ "$v" != "''" ] && echo "  $k" || echo "  $k  (EMPTY)"; }; done < "$OUT"
echo "Now double-click build-ios.command."
