#!/bin/sh
printf '\033c\033]0;%s\a' Vibekour
base_path="$(dirname "$(realpath "$0")")"
"$base_path/Nowy projekt gry.x86_64" "$@"
