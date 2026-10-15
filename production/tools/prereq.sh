#!/bin/bash
# production/tools/prereq.sh -- install gm's Python packages.  Run by `make prereq`.
#
# Usage: prereq.sh <requirements.txt> <venv dir>
#
# Where: never into the interpreter itself.  Distro Pythons (Debian / Ubuntu 23.04+) and
# uv-managed ones are "externally managed" (PEP 668): pip refuses them, with or without
# --user, and --break-system-packages would let pip overwrite what the distro / uv owns
# (pip before 23.0.1 does not even know the flag).  So:
#   - an active virtual environment ($VIRTUAL_ENV) gets the packages;
#   - otherwise <venv dir> (GM_VENV, default <tree>/.venv), created when missing.  gm puts its
#     bin/ first on PATH (env.mk), so make finds it without `source .venv/bin/activate`.
# How: uv when it is on PATH (or UV=<path>): it creates the venv from any Python >= 3.12 it
# finds, or fetches one, and installs much faster.  Otherwise `python -m venv` + pip, from the
# first Python >= 3.12 among GM_PYTHON_CANDIDATES.  uv is never downloaded from here.

set -euo pipefail

reqs=${1:?usage: prereq.sh <requirements.txt> <venv dir>}
venv=${2-}
min_major=3 min_minor=12
min="$min_major.$min_minor"
candidates=${GM_PYTHON_CANDIDATES:-python3 python3.15 python3.14 python3.13 python3.12}

say() { echo "gm prereq: $*"; }
die() { echo "gm prereq: $*" >&2; exit 1; }
run() { echo "+ $*"; "$@"; }
new_enough() { "$1" -c "import sys; sys.exit(sys.version_info < ($min_major, $min_minor))" 2>/dev/null; }

[ -f "$reqs" ] || die "no $reqs"
uv=${UV:-$(command -v uv 2>/dev/null || true)}

if [ -n "${VIRTUAL_ENV:-}" ]; then
    py=$VIRTUAL_ENV/bin/python3
    [ -x "$py" ] || die "VIRTUAL_ENV=$VIRTUAL_ENV has no bin/python3"
    new_enough "$py" || die "the active venv $VIRTUAL_ENV is $("$py" -V 2>&1); gm needs Python >= $min"
    say "installing into the active venv $VIRTUAL_ENV"
else
    [ -n "$venv" ] || die "GM_VENV is empty and no venv is active: activate one, or leave GM_VENV at its default"
    py=$venv/bin/python3
    if [ ! -x "$py" ]; then
        # A venv this run created goes again if the run fails: a half-made one would be put on
        # PATH by every later make.
        trap 'rm -rf "$venv"' EXIT
        if [ -n "$uv" ]; then
            run "$uv" venv --python ">=$min" "$venv" \
                || die "uv could not create $venv with a Python >= $min"
        else
            base=
            for c in $candidates; do
                c=$(command -v "$c" 2>/dev/null) || continue
                if new_enough "$c"; then base=$c; break; fi
            done
            [ -n "$base" ] || die "no Python >= $min among: $candidates
    Rocky / RHEL: dnf install python3.12     Debian / Ubuntu: apt install python3 python3-venv
    or install uv (https://docs.astral.sh/uv/), which fetches a Python itself"
            run "$base" -m venv "$venv" \
                || die "$base -m venv failed.  Debian / Ubuntu: apt install python3-venv (or python3.N-venv); or install uv"
        fi
    fi
    new_enough "$py" || die "$venv is $("$py" -V 2>&1); gm needs Python >= $min.  Remove it (rm -rf $venv) and rerun"
    say "installing into $venv (make uses it without activation)"
fi

if [ -n "$uv" ]; then
    run "$uv" pip install --python "$py" -r "$reqs"
else
    # A venv uv made has no pip; ensurepip brings the bundled one, offline.
    "$py" -m pip --version >/dev/null 2>&1 || run "$py" -m ensurepip --default-pip
    run "$py" -m pip install --disable-pip-version-check -r "$reqs"
fi
trap - EXIT
say "done.  python: $("$py" -V 2>&1)"
