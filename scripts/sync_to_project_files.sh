#!/usr/bin/env bash
# Copies source (no build caches, no secrets) to the shared project folder.
set -euo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-/mnt/project-files/zahi-life}"
mkdir -p "$DEST"
tar -C "$SRC" -cf - \
  --exclude='.dart_tool' --exclude='build' --exclude='node_modules' --exclude='.gradle' \
  --exclude='dist' --exclude='*.iml' --exclude='.idea' --exclude='local.properties' \
  --exclude='.flutter-plugins*' --exclude='Pods' --exclude='.env' --exclude='*.keystore' --exclude='*.jks' \
  --exclude='.git' . | tar -C "$DEST" -xf -
