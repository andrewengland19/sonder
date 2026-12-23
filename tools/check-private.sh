#!/bin/bash
# Looks for private details in everything git tracks and in every past commit.
# Prints file names and line numbers only, so a real secret isn't repeated on screen.
set -uo pipefail
cd "$(dirname "$0")/.."

SECRETS='sk-ant-[A-Za-z0-9_-]{8}|gh[pousr]_[A-Za-z0-9]{20}|github_pat_[A-Za-z0-9_]{20}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30}|xox[baprs]-[0-9A-Za-z-]{10}|BEGIN [A-Z ]*PRIVATE KEY'
PERSONAL='/Users/[a-z]|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.(com|net|org|edu|io|me)'
ALLOWED='you@example\.com'
FILES='(^|/)(local\.env|[^/]*\.(env|key|pem|p12|p8|mobileprovision)|[0-9]{4}-[0-9]{2}-[0-9]{2}[^/]*\.md|questions-backup\.md)$'
found=0

report() { if [ -n "$1" ]; then echo "$2"; echo "$1" | sort -u | sed 's/^/  /'; found=1; fi; }
scan() { grep -vE "$ALLOWED|^[^:]*(:[^:]*)?tools/check-private\.sh:" | cut -d: -f"$1"; }

report "$(git grep -nIE "$SECRETS|$PERSONAL" | scan 1,2)" "In the current files:"
report "$(git ls-files | grep -E "$FILES")" "Files that shouldn't be tracked:"
if commits=$(git rev-list --all 2>/dev/null) && [ -n "$commits" ]; then
  report "$(echo "$commits" | xargs git grep -nIE "$SECRETS|$PERSONAL" | scan 1,2,3)" "In past commits (commit:file:line):"
  report "$(git log --all --name-only --format= | grep -E "$FILES")" "Files that shouldn't be in past commits:"
fi
report "$(git log --all --format='%ae%n%ce' 2>/dev/null | grep -vE '@users\.noreply\.github\.com$|^noreply@github\.com$')" "Commit email addresses that aren't GitHub no-reply:"

[ $found -eq 0 ] && echo "Nothing private found."
exit $found
