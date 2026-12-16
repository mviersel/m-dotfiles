#!/usr/bin/env bash
set -euo pipefail

BREWFILE="${1:-Brewfile}"

# Colors
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[31m'
RESET=$'\033[0m'

# Check dependencies
for cmd in brew jq; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: $cmd is not installed."
        exit 1
    fi
done

# Check Brewfile
if [[ ! -f "$BREWFILE" ]]; then
    echo "Error: Brewfile not found: $BREWFILE"
    exit 1
fi

ok=0
deprecated=0
disabled=0
errors=0

echo "Auditing $BREWFILE..."
echo

while read -r kind name; do
    if [[ "$kind" == "cask" ]]; then
        flag="--cask"
        key="casks"
    else
        flag="--formula"
        key="formulae"
    fi

    if ! metadata=$(brew info --json=v2 "$flag" "$name" 2>&1); then
        printf "${RED}[ERROR]${RESET}      %s\n" "$name"
        printf "             %s\n" "$metadata"
        errors=$((errors + 1))
        continue
    fi

    if ! package=$(jq -e --arg key "$key" \
        '.[$key][0] // empty' <<<"$metadata"); then
        printf "${RED}[ERROR]${RESET}      %s: invalid metadata\n" "$name"
        errors=$((errors + 1))
        continue
    fi

    if [[ $(jq -r '.disabled' <<<"$package") == "true" ]]; then
        reason=$(jq -r '.disable_reason // "Unknown"' <<<"$package")

        printf "${RED}[DISABLED]${RESET}   %s: %s\n" "$name" "$reason"
        disabled=$((disabled + 1))

    elif [[ $(jq -r '.deprecated' <<<"$package") == "true" ]]; then
        reason=$(jq -r '.deprecation_reason // "Unknown"' <<<"$package")

        printf "${YELLOW}[DEPRECATED]${RESET} %s: %s\n" "$name" "$reason"
        deprecated=$((deprecated + 1))

    else
        printf "${GREEN}[OK]${RESET}         %s\n" "$name"
        ok=$((ok + 1))
    fi

done < <(
    sed -nE 's/^[[:space:]]*(brew|cask)[[:space:]]+"([^"]+)".*/\1 \2/p' "$BREWFILE"
)

echo
echo "Audit summary"
echo "────────────────────────────"
printf "${GREEN}OK:          %d${RESET}\n" "$ok"
printf "${YELLOW}Deprecated:  %d${RESET}\n" "$deprecated"
printf "${RED}Disabled:    %d${RESET}\n" "$disabled"
printf "${RED}Errors:      %d${RESET}\n" "$errors"
printf "Total:       %d\n" "$((ok + deprecated + disabled + errors))"
