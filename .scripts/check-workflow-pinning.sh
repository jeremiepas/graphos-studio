#!/usr/bin/env bash
# CI supply-chain policy for .github/workflows/*.yml (ported from the Graphos
# monorepo's scripts/check-workflow-pinning.sh, AVI-1521, and extended):
#
#   1. every remote `uses:` is pinned to a full 40-character commit SHA (local
#      `uses: ./path` actions are exempt; `docker://` is refused);
#   2. every workflow declares a top-level `permissions:` block;
#   3. no workflow is triggered by `pull_request_target`;
#   4. no `${{ github.event.* }}` expression is interpolated into a `run:`
#      script (pass it through `env:` instead);
#   5. every `github:NixOS/nixpkgs` reference is `${NIXPKGS_REV}` (resolved by
#      .scripts/nixpkgs-rev.sh from devenv.yaml), never a literal revision, and
#      devenv.lock locks the same revision as devenv.yaml.
#
# Run in CI by .github/workflows/policy.yml, or locally:
#   .scripts/check-workflow-pinning.sh
set -euo pipefail

root="${CHECK_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

mapfile -t files < <(
  find "$root/.github/workflows" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) | sort
)

if [ "${#files[@]}" -eq 0 ]; then
  echo "check-workflow-pinning: no workflow files found under $root" >&2
  exit 1
fi

fail=0
err() { # file line message
  printf '::error file=%s,line=%s::%s\n' "$1" "$2" "$3"
  fail=1
}

for file in "${files[@]}"; do
  rel=${file#"$root/"}

  if ! grep -qE '^permissions:' "$file"; then
    err "$rel" 1 'missing top-level "permissions:" block (declare least privilege, e.g. "contents: read")'
  fi

  while IFS= read -r hit; do
    err "$rel" "${hit%%:*}" 'pull_request_target runs with write token and secrets; use pull_request'
  done < <(grep -nE '^[[:space:]]*(on:[[:space:]]*)?-?[[:space:]]*\[?[^#]*\bpull_request_target\b' "$file" | grep -vE '^[0-9]+:[[:space:]]*#' || true)

  while IFS= read -r hit; do
    lineno=${hit%%:*}
    value=${hit#*:}
    value=${value#*uses:}
    value=${value%%#*}
    value=$(printf '%s' "$value" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
    value=${value//\"/}
    value=${value//\'/}

    case "$value" in
      ./*) continue ;;
      docker://*)
        err "$rel" "$lineno" 'docker:// images cannot be SHA-pinned; use a pinned action or a local action'
        continue
        ;;
    esac

    if [[ ! "$value" =~ @[0-9a-f]{40}$ ]]; then
      err "$rel" "$lineno" "uses: $value is not pinned to a full 40-character commit SHA"
    fi
  done < <(grep -nE '^[[:space:]]*(-[[:space:]]+)?uses:' "$file" || true)

  # `${{ github.event.* }}` inside a `run:` script (inline or block scalar).
  while IFS= read -r hit; do
    # shellcheck disable=SC2016 # literal ${{ }} / ${NIXPKGS_REV} in the message
    err "$rel" "$hit" '${{ github.event.* }} interpolated into run: (script injection); pass it through env:'
  done < <(
    awk '
      function indent(s) { match(s, /^ */); return RLENGTH }
      {
        line = $0
        if (inrun && line !~ /^[[:space:]]*$/ && indent(line) <= runindent) inrun = 0
        if (line ~ /^[[:space:]]*(-[[:space:]]+)?run:/) {
          runindent = indent(line)
          if (line ~ /^[[:space:]]*-[[:space:]]/) runindent += 2
          inrun = 1
        }
        if (inrun && line !~ /^[[:space:]]*#/ && line ~ /\$\{\{[^}]*github\.event\./) print NR
      }' "$file"
  )

  while IFS= read -r hit; do
    lineno=${hit%%:*}
    text=${hit#*:}
    if ! grep -qE 'github:NixOS/nixpkgs/\$\{?NIXPKGS_REV\}?#' <<<"$text" ||
      grep -qE 'github:NixOS/nixpkgs/[0-9a-f]{7,40}' <<<"$text"; then
      # shellcheck disable=SC2016 # literal ${{ }} / ${NIXPKGS_REV} in the message
      err "$rel" "$lineno" 'nixpkgs reference must be github:NixOS/nixpkgs/${NIXPKGS_REV} (see .scripts/nixpkgs-rev.sh)'
    fi
  done < <(grep -nE '^[^#]*github:NixOS/nixpkgs' "$file" || true)

  if grep -qE 'NIXPKGS_REV' "$file" && ! grep -qE 'nixpkgs-rev\.sh' "$file"; then
    err "$rel" 1 'uses NIXPKGS_REV without resolving it through .scripts/nixpkgs-rev.sh'
  fi
done

# devenv.lock must lock the revision devenv.yaml pins.
if [ -f "$root/devenv.lock" ]; then
  pinned=$(sed -nE 's|^[[:space:]]*url:[[:space:]]*github:NixOS/nixpkgs/([0-9a-f]{40}).*|\1|p' "$root/devenv.yaml")
  if ! grep -qE "\"rev\": \"${pinned}\"" "$root/devenv.lock" || [ -z "$pinned" ]; then
    err devenv.lock 1 "devenv.lock does not lock nixpkgs at the devenv.yaml pin (${pinned:-none}); run devenv update nixpkgs"
  fi
fi

if [ "$fail" -ne 0 ]; then
  echo "" >&2
  echo "CI supply-chain policy violated; see the header of .scripts/check-workflow-pinning.sh." >&2
  exit 1
fi

echo "OK: ${#files[@]} workflow file(s): SHA-pinned, permissions declared, nixpkgs resolved from devenv.yaml"
