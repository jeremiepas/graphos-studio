#!/usr/bin/env bash
# Packages the built Studio and Mnemo bundles into a versioned, checksummed
# tarball (change `publish-bundles`). Run by .github/workflows/release-bundles.yml
# after `elm make --optimize`, or locally:
#
#   .scripts/package-bundles.sh OUT_DIR LABEL
#
# LABEL is the tag (`v0.1.13`) or a commit SHA prefix. Inputs, all from the
# environment so the script never builds anything itself:
#   NIXPKGS_REV   the nixpkgs revision Elm came from (.scripts/nixpkgs-rev.sh)
#   ELM_VERSION   `elm --version`
#   COMMIT        the source commit (default: git rev-parse HEAD)
#
# Writes into OUT_DIR:
#   studio-LABEL.tar.gz   public/studio.js, public/index.html, public/ports.js,
#                         public/vendor/, public/mnemo/{mnemo.js,index.html,boot.js,chat-stream.js},
#                         assets/, manifest.json, and SHA256SUMS (of every file inside)
#   manifest.json         the same manifest, standalone
#   SHA256SUMS            the sha256 of the tarball and of manifest.json
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ "$#" -ne 2 ]; then
  echo "usage: package-bundles.sh OUT_DIR LABEL" >&2
  exit 2
fi
out=$1
label=$2

: "${NIXPKGS_REV:?NIXPKGS_REV is not set}"
: "${ELM_VERSION:?ELM_VERSION is not set}"
commit=${COMMIT:-$(git -C "${REPO}" rev-parse HEAD)}

for f in public/studio.js public/mnemo/mnemo.js public/mnemo/index.html public/mnemo/boot.js public/mnemo/chat-stream.js; do
  if [ ! -s "${REPO}/${f}" ]; then
    echo "package-bundles: ${f} is missing or empty; build the bundles first" >&2
    exit 1
  fi
done

mkdir -p "${out}"
out=$(cd "${out}" && pwd)
stage=$(mktemp -d)
trap 'rm -rf "${stage}"' EXIT

mkdir -p "${stage}/public/mnemo"
cp "${REPO}/public/studio.js" "${REPO}/public/index.html" "${REPO}/public/ports.js" "${stage}/public/"
cp -r "${REPO}/public/vendor" "${stage}/public/vendor"
cp "${REPO}/public/mnemo/mnemo.js" "${REPO}/public/mnemo/index.html" "${REPO}/public/mnemo/boot.js" "${REPO}/public/mnemo/chat-stream.js" "${stage}/public/mnemo/"
cp -r "${REPO}/assets" "${stage}/assets"

built_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# manifest.json: sha256 of every payload file, sorted by path.
files_json=$(
  cd "${stage}"
  find . -type f | LC_ALL=C sort | sed 's|^\./||' | while IFS= read -r f; do
    printf '%s\t%s\n' "${f}" "$(sha256sum "${f}" | cut -d' ' -f1)"
  done | awk -F'\t' 'BEGIN { printf "{"; sep = "" } { printf "%s\n    \"%s\": \"%s\"", sep, $1, $2; sep = "," } END { printf "\n  }" }'
)
cat > "${stage}/manifest.json" <<JSON
{
  "version": "${label}",
  "commit": "${commit}",
  "nixpkgs_rev": "${NIXPKGS_REV}",
  "elm_version": "${ELM_VERSION}",
  "built_at": "${built_at}",
  "files": ${files_json}
}
JSON

# SHA256SUMS inside the tarball covers every file, the manifest included.
(cd "${stage}" && find . -type f | LC_ALL=C sort | sed 's|^\./||' | xargs sha256sum > "${stage}.sums")
mv "${stage}.sums" "${stage}/SHA256SUMS"

tarball="studio-${label}.tar.gz"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(date -u -d "${built_at}" +%s)" \
  -C "${stage}" -cf - . | gzip -n > "${out}/${tarball}"

cp "${stage}/manifest.json" "${out}/manifest.json"
(cd "${out}" && sha256sum "${tarball}" manifest.json > SHA256SUMS)

echo "packaged ${out}/${tarball}" >&2
