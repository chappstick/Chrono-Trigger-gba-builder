#!/usr/bin/env bash
# Check a GBA image made by build.sh against the upstream test recordings.
# usage: ./test.sh out/ct-handheld.gba [--all] [--own-time] [-j N]
exec python3 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scripts/run_tests.py" "$@"
