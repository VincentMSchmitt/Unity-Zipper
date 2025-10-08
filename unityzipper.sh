#!/usr/bin/env bash
# =============================================
# unityzipper.sh
# Create a clean Unity project ZIP for sharing
# Works on macOS and Linux
# Usage:
#   unityzipper <project-folder>
# =============================================

set -e

# --- check argument ---
if [ -z "$1" ]; then
  echo "❌ Usage: unityzipper <path-to-unity-project>"
  exit 1
fi

# --- normalize and check path ---
PROJECT_PATH=$(realpath "$1" 2>/dev/null || (cd "$1" && pwd))
if [ ! -d "$PROJECT_PATH" ]; then
  echo "❌ Error: Folder not found: $PROJECT_PATH"
  exit 1
fi

PROJECT_NAME=$(basename "$PROJECT_PATH")
PARENT_DIR=$(dirname "$PROJECT_PATH")
DATE=$(date +"%d-%m-%Y")
ZIP_NAME="${PROJECT_NAME}_${DATE}.zip"
STAGING_DIR="/tmp/${PROJECT_NAME}_staging"

# --- clean old staging dir ---
rm -rf "$STAGING_DIR"

echo "🧹 Creating Unity project ZIP for: $PROJECT_NAME"
echo "📂 Project path: $PROJECT_PATH"
echo "📦 Output: $PARENT_DIR/$ZIP_NAME"

# --- copy essential files only ---
mkdir -p "$STAGING_DIR"
cd "$PROJECT_PATH"

for dir in Assets Packages ProjectSettings; do
  if [ -d "$dir" ]; then
    echo "📁 Adding: $dir/"
    cp -R "$dir" "$STAGING_DIR/"
  fi
done

# --- optional top-level files ---
for f in RuntimeActionBindings.json README README.md LICENSE LICENCE NOTICE; do
  [ -f "$f" ] && cp "$f" "$STAGING_DIR/"
done

# --- create ZIP archive ---
cd "$(dirname "$STAGING_DIR")"
zip -r -q "$ZIP_NAME" "$(basename "$STAGING_DIR")"

# --- move ZIP to parent of project ---
mv "$ZIP_NAME" "$PARENT_DIR/"

# --- cleanup ---
rm -rf "$STAGING_DIR"

echo "✅ Done! Created: $PARENT_DIR/$ZIP_NAME"