#!/usr/bin/env bash
# Tools for build.sh and test.sh on Debian, Ubuntu and their derivatives.
set -euo pipefail
sudo=""
[ "$(id -u)" = 0 ] || sudo=sudo
$sudo apt-get update
$sudo apt-get install -y git cmake ninja-build python3 build-essential \
    gcc-arm-none-eabi libnewlib-arm-none-eabi binutils-arm-none-eabi \
    libmgba-dev zlib1g-dev
