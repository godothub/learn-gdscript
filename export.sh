#!/usr/bin/env sh
set -eu

usage() {
	cat <<'EOF'
Usage:
  ./export.sh prepare
  ./export.sh clean
  ./export.sh web

Set GODOT_BINARY=/path/to/Godot if godot or godot4 is not on PATH.
EOF
}

find_godot() {
	if [ -n "${GODOT_BINARY:-}" ]; then
		printf '%s\n' "$GODOT_BINARY"
		return
	fi

	printf '%s\n' "Error: Godot executable not found. Set GODOT_BINARY or add godot to PATH." >&2
	exit 1
}

prepare_lgd() {
	find course -type f -name '*.gd' -exec sh -c '
		for file do
			cp "$file" "${file%.gd}.lgd"
		done
	' sh {} +
}

clean_lgd() {
	find course -type f -name '*.lgd' -delete
}

export_preset() {
	preset="$1"
	godot_binary="$(find_godot)"
	prepare_lgd
	mkdir -p build
	"$godot_binary" --headless --quiet --no-window --export-release "$preset"
}

command="${1:-}"

case "$command" in
	prepare)
		prepare_lgd
		;;
	clean)
		clean_lgd
		;;
	web)
		export_preset "Web"
		;;
	-h|--help|"")
		usage
		;;
	*)
		usage >&2
		exit 1
		;;
esac
