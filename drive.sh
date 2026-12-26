#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
if [[ ! -x dist/Drive ]]; then
    tools/bootstrap.sh
    tools/export.sh
fi
exec ./dist/Drive "$@"
