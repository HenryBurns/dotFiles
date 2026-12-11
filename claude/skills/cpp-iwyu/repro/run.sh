#!/bin/bash
# Who does iwyu charge for a dependent call in a template? Runs user_vec.cpp, which instantiates
# ptl::vector<Mine>, against four ways alloc_base.h can reach tune_get, in a docker image that has iwyu.
# Prints "has correct" when user_vec.cpp is not charged, or the include iwyu wants it to add.
#
#   alias       alloc_base.h includes tune_alias.h, which includes tune.h (no export)
#   transitive  alloc_base.h includes other.h, which happens to include tune.h
#   direct      alloc_base.h includes tune.h itself
#   export      the same, with // IWYU pragma: export
#
# Usage: run.sh [IMAGE [IWYU_CMD]]  -- IMAGE defaults to $IWYU_IMAGE, else the newest local image whose name contains "iwyu".
here=$(cd "$(dirname "$0")" && pwd)
img=${1:-${IWYU_IMAGE:-$(docker images --format "{{.Repository}}:{{.Tag}}" | grep -m1 "iwyu")}}
cmd=${2:-/usr/local/compilers/clang20/bin/include-what-you-use-20 -resource-dir /usr/local/compilers/clang20/lib/clang/20}
for v in alias transitive direct export; do
    d=$(mktemp -d /tmp/iwyu-repro-$v.XXXX)
    cp "$here"/*.h "$here"/user_vec.cpp "$d"/
    case $v in
        alias) ;;
        transitive) sed -i 's|#include "tune_alias.h"|#include "other.h"|; s|(void)tune_get|(void)lib::tune_get|' "$d/alloc_base.h" ;;
        direct) sed -i 's|#include "tune_alias.h"|#include "tune.h"|; s|(void)tune_get|(void)lib::tune_get|' "$d/alloc_base.h" ;;
        export) sed -i 's|#include "tune_alias.h"|#include "tune.h" // IWYU pragma: export|; s|(void)tune_get|(void)lib::tune_get|' "$d/alloc_base.h" ;;
    esac
    res=$(docker run --rm -v "$d":/r -w /r --entrypoint bash "$img" \
          -c "$cmd -std=c++20 -stdlib=libstdc++ -Xiwyu --no_fwd_decls -I. user_vec.cpp 2>&1" \
          | grep -E 'has correct|^#include "tune' | head -1)
    printf '%-11s %s\n' "$v" "${res:-NO RESULT (compile error? run the docker command by hand)}"
done
