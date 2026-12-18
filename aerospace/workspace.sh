#!/usr/bin/env bash
# Usage:
#   workspace.sh new     create a new workspace (highest number + 1) and move the focused window there
#   workspace.sh remove  move every window of the focused workspace to the previous workspace
#                        on this monitor (or the next one if it's the first), then focus it
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
here="$(cd "$(dirname "$0")" && pwd)"

case "$1" in
    new)
        max=$(aerospace list-workspaces --all | grep -E '^[0-9]+$' | sort -n | tail -1)
        target=$((${max:-0} + 1))
        aerospace move-node-to-workspace --focus-follows-window "$target" &&
            "$here/arrange.sh" --focused
        ;;
    remove)
        current=$(aerospace list-workspaces --focused)
        target=$(aerospace list-workspaces --monitor focused | awk -v cur="$current" '
            $0 == cur { found = 1; next }
            !found    { prev = $0 }
            found && next_ws == "" { next_ws = $0 }
            END       { print (prev != "" ? prev : next_ws) }')
        [ -z "$target" ] && exit 0 # only workspace on this monitor
        aerospace list-windows --workspace "$current" --format '%{window-id}' | while read -r id; do
            aerospace move-node-to-workspace --window-id "$id" "$target"
        done
        aerospace workspace "$target"
        "$here/arrange.sh" "$target"
        ;;
    *)
        echo "usage: $0 new|remove" >&2
        exit 1
        ;;
esac
