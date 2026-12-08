#!/usr/bin/env bash
# Turns compiler/linker errors in a build log into one GitHub Actions error annotation, so the cause of a
# failed build shows on the run's summary page without opening the log.
# Usage: scripts/ci-annotate-errors.sh <build.log>
set -uo pipefail
log=${1:?usage: $0 <build.log>}
[[ -f "$log" ]] || exit 0
errors=$(grep -E "(error|Error)[: ]|undefined reference|(^|/)ld: |FAILED:" "$log" | head -n 80)
# The end of the log always follows: with command tracing on, it names the command that failed.
errors="${errors:+$errors
...
}$(tail -n 25 "$log")"
# Annotations are single-line: encode %, CR and LF as the runner expects.
errors=${errors//'%'/'%25'}
errors=${errors//$'\r'/'%0D'}
errors=${errors//$'\n'/'%0A'}
echo "::error title=Build failed::$errors"
