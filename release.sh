#!/usr/bin/env bash
# Zips HEAD and uploads it to the mod portal as a new release. FACTORIO_TOKEN_REF must be a
# 1Password reference (op://...) to an API key with the "ModPortal: Upload Mods" usage.
set -euo pipefail; cd "$(dirname "$0")"
name=$(jq -r .name info.json); version=$(jq -r .version info.json); zip="$(mktemp -d)/${name}_$version.zip"
git archive --format=zip --prefix="${name}_$version/" -o "$zip" HEAD
url=$(op read "$FACTORIO_TOKEN_REF" | sed 's/^/Authorization: Bearer /' | curl -sS --fail-with-body -H @- --form-string mod="$name" https://mods.factorio.com/api/v2/mods/releases/init_upload | jq -er .upload_url)
curl -sS --fail-with-body -F file=@"$zip" "$url"; echo
