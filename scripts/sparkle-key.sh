#!/bin/bash
# Creates the Sparkle signing key if the login keychain has none, then writes its
# public key into the project. Safe to rerun: an existing key is reused, never replaced.
#
# Usage: scripts/sparkle-key.sh [--backup <file>] [--import <file>]
#   --backup <file>  also export the private key to <file> (must be outside the repository)
#   --import <file>  load a private key exported on another Mac instead of creating one
#
# To rotate a lost or leaked key, delete "Private key for signing Sparkle updates" in
# Keychain Access and rerun. Keep the same Developer ID team for that release, since
# installed copies accept a new key only when the Developer ID signature still matches.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd -P)"

BACKUP="" IMPORT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --backup) BACKUP="${2:?--backup needs a file}"; shift 2 ;;
    --import) IMPORT="${2:?--import needs a file}"; shift 2 ;;
    *) echo "usage: scripts/sparkle-key.sh [--backup <file>] [--import <file>]" >&2; exit 1 ;;
  esac
done

PROJECT=Katak.xcodeproj/project.pbxproj
TOOL=.build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys
if [ ! -x "$TOOL" ]; then
  xcodebuild -project Katak.xcodeproj -scheme Katak -derivedDataPath .build -resolvePackageDependencies >/dev/null
fi

if [ -n "$IMPORT" ]; then
  "$TOOL" -f "$IMPORT" >/dev/null
elif ! "$TOOL" -p >/dev/null 2>&1; then
  "$TOOL" >/dev/null
fi

KEY="$("$TOOL" -p)"
if ! [[ "$KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
  echo "error: unexpected public key from generate_keys: $KEY" >&2; exit 1
fi
sed -i '' -E "s|SPARKLE_PUBLIC_ED_KEY = \"[^\"]*\";|SPARKLE_PUBLIC_ED_KEY = \"$KEY\";|g" "$PROJECT"
echo "Public key written to $PROJECT: $KEY"

if [ -n "$BACKUP" ]; then
  mkdir -p "$(dirname "$BACKUP")"
  DIR="$(cd "$(dirname "$BACKUP")" && pwd -P)"
  case "$DIR/" in "$ROOT"/*) echo "error: keep the private key backup outside the repository." >&2; exit 1 ;; esac
  if [ -e "$BACKUP" ]; then echo "error: $BACKUP already exists." >&2; exit 1; fi
  (umask 077; "$TOOL" -x "$BACKUP" >/dev/null)
  echo "Private key exported to $BACKUP. Move it to a password manager."
fi
