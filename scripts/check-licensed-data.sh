#!/bin/sh
# Fails if anything from a licensed name book is in the repository. See docs/LICENSED_BOOK.md.
set -eu
cd "$(dirname "$0")/.."
fail=0

if git ls-files | grep -E '(^|/)LicensedBook/|(^|/)(grant|license-grant)\.json$'; then
    echo "check-licensed-data: a file of a licensed book is tracked" >&2
    fail=1
fi
if git grep -nE '"status" *: *"licensed"' -- '*.json'; then
    echo "check-licensed-data: a book that says it is licensed is tracked" >&2
    fail=1
fi
# A color number from the best-known licensed system, such as three or four digits and a paper letter.
if git grep -nIE '(PANTONE|PMS)[®™]? *[0-9]{2,4}|[0-9]{2}-[0-9]{4} *(TCX|TPX|TPG|TCS)' -- ':!scripts/check-licensed-data.sh'; then
    echo "check-licensed-data: a licensed color number is in a tracked file" >&2
    fail=1
fi
if grep -nE 'LICENSED_BOOK_FLAG: *"?[A-Za-z]' App/project.yml; then
    echo "check-licensed-data: the licensed slot is switched on in App/project.yml" >&2
    fail=1
fi
[ "$fail" -eq 0 ] && echo "check-licensed-data: OK"
exit "$fail"
