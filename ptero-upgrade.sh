#!/usr/bin/env bash
#
# ptero-upgrade.sh - compatibility wrapper
#
# ptero-upgrade.sh grew into PteroKit (pterokit.sh), which installs, updates and
# upgrades Pterodactyl. This wrapper keeps old commands and links working:
#
#   ./ptero-upgrade.sh [options]             -> pterokit.sh upgrade [options]
#   ./ptero-upgrade.sh --rollback <dir>      -> pterokit.sh rollback <dir>
#
# SPDX-License-Identifier: MIT

set -euo pipefail

PTEROKIT_URL="https://raw.githubusercontent.com/sluhtie/ptero-update-script/main/pterokit.sh"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)" || here=""

if [[ -n $here && -f $here/pterokit.sh ]]; then
    kit="$here/pterokit.sh"
else
    kit="$(mktemp /tmp/pterokit.XXXXXX)"
    echo "[INFO]  Downloading PteroKit from ${PTEROKIT_URL} ..."
    curl -fsSL -o "$kit" "$PTEROKIT_URL"
fi

echo "[INFO]  ptero-upgrade.sh is now part of PteroKit. Next time run: pterokit.sh upgrade"
for arg in "$@"; do
    if [[ $arg == --rollback ]]; then
        exec bash "$kit" "$@"
    fi
done
exec bash "$kit" upgrade "$@"
