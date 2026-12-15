#!/bin/bash
# Brings your server settings (kept as GitHub repository variables and a secret) to this Mac, for
# build-ios.command. Nothing secret ever passes through GitHub unencrypted:
#   1. This makes a key pair on your Mac (the private half never leaves it) and shows the public half.
#   2. The "Export build settings" GitHub workflow encrypts your settings to that public half.
#   3. You download its artifact and drop it here; this opens it and saves ~/.readest-ios-build.env.
set -euo pipefail
KEY="$HOME/.readest-settings-key.pem"
OUT="$HOME/.readest-ios-build.env"
[ "$(uname)" = "Darwin" ] || { echo "Run this on your Mac."; exit 1; }
finish() { if [ -t 0 ]; then read -r -p "Press Enter to close. " _ || true; fi; }
trap finish EXIT

if [ ! -f "$KEY" ]; then
  umask 077
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$KEY"
  chmod 600 "$KEY"
  echo "Made your key pair: $KEY (keep it; it stays on this Mac)."
fi
PUB="$(openssl pkey -in "$KEY" -pubout | base64 | tr -d '\n')"
printf '%s' "$PUB" | pbcopy
echo
echo "Your public key (also copied to your clipboard, it is safe to share):"
echo
echo "$PUB"
echo
echo "Now: give that key to whoever runs the 'Export build settings' workflow, wait for it to finish,"
echo "then on its run page download the artifact 'build-settings-encrypted' (a zip) from the bottom."
echo
read -r -p "Drag the downloaded zip onto this window and press Enter (or just Enter to stop for now): " ZIP
ZIP="${ZIP%\"}"; ZIP="${ZIP#\"}"; ZIP="${ZIP//\\ / }"
[ -n "$ZIP" ] || { echo "Run this again when you have the zip."; exit 0; }
[ -f "$ZIP" ] || { echo "No such file: $ZIP"; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"; finish' EXIT
unzip -q "$ZIP" -d "$WORK"
openssl pkeyutl -decrypt -inkey "$KEY" -pkeyopt rsa_padding_mode:oaep -in "$WORK/key.enc" -out "$WORK/key.txt"
read -r KEYHEX IVHEX < "$WORK/key.txt"
umask 077
openssl enc -d -aes-256-cbc -K "$KEYHEX" -iv "$IVHEX" -in "$WORK/settings.env.enc" -out "$OUT"
chmod 600 "$OUT"
echo
echo "Saved your settings to $OUT. These are set (values hidden):"
sed -E 's/=.*/=…/' "$OUT" | while read -r line; do case "$line" in *"=…") n="${line%=…}"; v="$(grep -E "^$n=" "$OUT" | head -1 | cut -d= -f2-)"; [ -n "$v" ] && [ "$v" != "''" ] && echo "  $n" || echo "  $n  (EMPTY)";; esac; done
echo
echo "Now double-click build-ios.command."
