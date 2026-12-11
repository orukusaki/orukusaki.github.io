#!/usr/bin/env bash
#
# Publish a firmware build to the web updater.
#
# Usage: scripts/release-firmware.sh [-y] <firmware.bin> <X.Y.Z> <stable|beta>
#
# Uploads the file to the Supabase "firmware" bucket as <X.Y.Z>-<channel>.bin and
# inserts a published row into public.firmware_releases. For a stable release, any
# published <X.Y.Z>-beta row is unpublished in the same transaction.
#
# Requires the Supabase CLI to be logged in and linked to the project in zola.toml
# (npx supabase login && npx supabase link). -y skips the confirmation prompt.

set -euo pipefail

usage() {
    echo "Usage: $0 [-y] <firmware.bin> <X.Y.Z> <stable|beta>" >&2
    exit 64
}

die() {
    echo "Error: $*" >&2
    exit 1
}

assume_yes=false
if [[ "${1:-}" == "-y" ]]; then
    assume_yes=true
    shift
fi
[[ $# -eq 3 ]] || usage

file=$1
semver=$2
channel=$3

repo_root=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo_root"

[[ -f "$file" ]] || die "file not found: $file"
[[ -s "$file" ]] || die "file is empty: $file"
[[ "$semver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.2.3, got: $semver"
[[ "$channel" == "stable" || "$channel" == "beta" ]] || die "channel must be stable or beta, got: $channel"

# The version and channel are validated above, so they are safe to put in SQL.
version="${semver}-${channel}"
object="${version}.bin"

# Read the project settings the website uses, so the release lands where the site looks.
supabase_section=$(sed -n '/^\[extra\.supabase\]/,/^\[/p' zola.toml)
site_url=$(sed -n 's/^url *= *"\(.*\)"/\1/p' <<<"$supabase_section")
anon_key=$(sed -n 's/^anon_key *= *"\(.*\)"/\1/p' <<<"$supabase_section")
bucket=$(sed -n 's/^firmware_bucket *= *"\(.*\)"/\1/p' <<<"$supabase_section")
[[ -n "$site_url" && -n "$anon_key" && -n "$bucket" ]] || die "could not read [extra.supabase] from zola.toml"

site_ref=$(sed -E 's#^https://([^.]+)\.supabase\.co/?$#\1#' <<<"$site_url")
linked_ref=$(cat supabase/.temp/project-ref 2>/dev/null || true)
[[ -n "$linked_ref" ]] || die "Supabase CLI is not linked; run: npx supabase link --project-ref $site_ref"
[[ "$linked_ref" == "$site_ref" ]] || die "CLI is linked to $linked_ref but zola.toml uses $site_ref"

# --agent no keeps the CLI's output plain, whoever runs this.
sb() {
    npx --yes supabase --agent no "$@"
}

sql_value() {
    sb db query --remote --read-only -o csv "$1" 2>/dev/null | tail -n 1
}

echo "Checking project $linked_ref..."

existing_rows=$(sql_value "select count(*) from public.firmware_releases where version = '$version'") \
    || die "could not query firmware_releases (is the CLI logged in?)"
[[ "$existing_rows" == "0" ]] || die "$version is already in firmware_releases"

if sb storage ls --remote --experimental "ss:///$bucket/" 2>/dev/null | grep -qxF "$object"; then
    die "$object is already in the $bucket bucket but has no table row.
If it is from an interrupted run, remove it and retry:
  npx supabase storage rm --remote --experimental ss:///$bucket/$object"
fi

unpublish_beta=false
if [[ "$channel" == "stable" ]]; then
    beta_rows=$(sql_value "select count(*) from public.firmware_releases where version = '${semver}-beta' and published")
    [[ "$beta_rows" != "0" ]] && unpublish_beta=true
fi

echo
echo "About to release to project $linked_ref:"
echo "  upload   $file ($(wc -c <"$file" | tr -d ' ') bytes) -> $bucket/$object"
echo "  insert   firmware_releases: version=$version channel=$channel"
$unpublish_beta && echo "  hide     ${semver}-beta (set published = false)"
echo

if ! $assume_yes; then
    read -r -p "Proceed? [y/N] " answer
    [[ "$answer" == "y" || "$answer" == "Y" ]] || die "cancelled, nothing changed"
fi

echo "Uploading $object..."
sb storage cp --remote --experimental --yes \
    --content-type application/octet-stream \
    "$file" "ss:///$bucket/$object" >/dev/null

sql="begin;
insert into public.firmware_releases (version, channel, storage_path)
values ('$version', '$channel', '$object');"
if $unpublish_beta; then
    sql+="
update public.firmware_releases set published = false where version = '${semver}-beta';"
fi
sql+="
commit;"

echo "Adding table row..."
if ! sb db query --remote --yes "$sql" >/dev/null; then
    die "the file was uploaded but the table row was not added.
Retry after removing the upload:
  npx supabase storage rm --remote --experimental ss:///$bucket/$object"
fi

# Check what the website will see, using its own publishable key.
echo "Verifying with the site's key..."
listed=$(curl -fsS "$site_url/rest/v1/firmware_releases?select=version&version=eq.$version" \
    -H "apikey: $anon_key") || die "could not read the release list with the site's key"
[[ "$listed" == *"\"$version\""* ]] || die "$version is not visible to the site (got: $listed)"
curl -fsSI "$site_url/storage/v1/object/public/$bucket/$object" >/dev/null \
    || die "$object is not downloadable from the public bucket"

echo
echo "Released $version. It is live in the updater now; no deploy is needed."
echo "Remember to add a changelog entry in templates/update.html and push."
