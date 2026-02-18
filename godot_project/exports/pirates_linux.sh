#!/bin/sh
printf '\033c\033]0;%s\a' Pirates
base_path="$(dirname "$(realpath "$0")")"
"$base_path/pirates_linux.x86_64" "$@"
