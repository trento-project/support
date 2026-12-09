#!/bin/bash

# SPDX-FileCopyrightText: SUSE LLC
# SPDX-License-Identifier: GPL-3.0-or-later

# Switch the supportconfig Trento plug-in and trento-support between the RPM versions and the fixed
# versions of the open trento-project/support pull requests, with bind mounts. Nothing on disk changes:
# "unshim" or a reboot brings the RPM versions back.
#
# Usage: sudo bash trento-shim.sh [--ref REF] [--dir DIR] shim|unshim|status
#   -r, --ref REF  branch, tag or commit to download from
#                  (env TRENTO_SHIM_REF, default: plugin-usr-local-bin)
#   -d, --dir DIR  absolute path of the folder for the downloaded files
#                  (env TRENTO_SHIM_DIR, default: /root/trento-fixed)
set -euo pipefail

REF=${TRENTO_SHIM_REF:-plugin-usr-local-bin}
DIR=${TRENTO_SHIM_DIR:-/root/trento-fixed}
PLUGIN=/usr/lib/supportconfig/plugins/trento
TOOL=/usr/bin/trento-support

# installed file -> path in the repository
declare -A SOURCES=(
	["$PLUGIN"]=packaging/suse/supportutils-plugin-trento/trento
	["$TOOL"]=trento-support.sh
)

die() {
	echo "trento-shim: $*" >&2
	exit 1
}

status() {
	local target
	for target in "$PLUGIN" "$TOOL"; do
		if mountpoint -q "$target"; then
			echo "$target: fixed ($(sha256sum "$target" | cut -c1-12))"
		else
			echo "$target: RPM ($(sha256sum "$target" | cut -c1-12))"
		fi
	done
	echo "rpm -V supportutils-plugin-trento:"
	rpm -V supportutils-plugin-trento | sed 's/^/  /' || true
}

unshim() {
	local target
	for target in "$PLUGIN" "$TOOL"; do
		while mountpoint -q "$target"; do
			umount "$target"
		done
	done
}

shim() {
	local target file
	# Download with the RPM versions in place, so a failed download leaves the host unchanged
	unshim
	mkdir -p "$DIR"
	for target in "$PLUGIN" "$TOOL"; do
		file="$DIR/$(basename "$target")"
		curl -fsSL -o "$file.new" "$BASE_URL/${SOURCES[$target]}" ||
			die "download failed: $BASE_URL/${SOURCES[$target]}"
		[[ "$(head -1 "$file.new")" == "#!/bin/bash" ]] ||
			die "not a bash script: $BASE_URL/${SOURCES[$target]}"
		chmod --reference="$target" "$file.new"
		mv "$file.new" "$file"
	done
	for target in "$PLUGIN" "$TOOL"; do
		mount --bind "$DIR/$(basename "$target")" "$target"
	done
	echo "Fixed versions from $REF are active."
}

USAGE="usage: sudo bash $0 [--ref REF] [--dir DIR] shim|unshim|status"
ARGS="$*"
COMMAND=""
while [[ $# -gt 0 ]]; do
	case "$1" in
	-r | --ref)
		[[ -n "${2:-}" ]] || die "$1 needs a value"
		REF=$2
		shift 2
		;;
	-d | --dir)
		[[ -n "${2:-}" ]] || die "$1 needs a value"
		DIR=$2
		shift 2
		;;
	shim | unshim | status)
		COMMAND=$1
		shift
		;;
	*) die "$USAGE" ;;
	esac
done
[[ -n "$COMMAND" ]] || die "$USAGE"
[[ "$DIR" == /* ]] || die "the folder must be an absolute path: $DIR"
BASE_URL="https://raw.githubusercontent.com/trento-project/support/$REF"

[[ $EUID -eq 0 ]] || die "run as root: sudo bash $0 $ARGS"
rpm -q --quiet supportutils-plugin-trento || die "supportutils-plugin-trento is not installed"

case "$COMMAND" in
shim) shim ;;
unshim) unshim ;;
esac
status
