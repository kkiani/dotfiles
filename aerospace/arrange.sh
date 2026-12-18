#!/usr/bin/env bash
# Enforce per-monitor layouts:
#   - Built-in display: flat accordion.
#   - External display: two columns (h_tiles root), each column a v_accordion,
#     so new windows stack on top of the focused column.
#
# Usage:
#   arrange.sh --window <id>   a window just landed on its workspace: slot it into a column
#   arrange.sh --focused       same, for the focused window
#   arrange.sh --reset         flatten the focused workspace and rebuild it
#   arrange.sh [workspace...]  rebuild the given workspaces (default: all visible ones)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

monitor_of() {
    aerospace list-workspaces --all --format '%{workspace}|%{monitor-name}' |
        awk -F'|' -v ws="$1" '$1 == ws { print $2 }'
}

# Prints "id|parent-layout" for tiled windows, in tree order.
tiled_windows() {
    aerospace list-windows --workspace "$1" --format '%{window-id}|%{window-parent-container-layout}' |
        grep -v '|floating$'
}

# Number of root children. Windows directly under the h_tiles root count one each;
# each run of nested (column) windows counts as one column.
root_children() {
    tiled_windows "$1" | awk -F'|' '
        $2 == "h_tiles" { n++; incol = 0; next }
        !incol          { n++; incol = 1 }
        END             { print n + 0 }'
}

make_columns_accordion() {
    tiled_windows "$1" | while IFS='|' read -r id layout; do
        [ "$layout" = "v_tiles" ] && aerospace layout --window-id "$id" v_accordion
    done
}

# Returns 0 if the workspace is on the built-in display (and was handled).
handle_builtin() {
    local ws="$1"
    [[ "$(monitor_of "$ws")" == *"Built-in"* ]] || return 1
    aerospace flatten-workspace-tree --workspace "$ws"
    aerospace layout --workspace "$ws" --root h_accordion
}

# Incremental: one window was added; join it into its neighbour's column if
# the root now has more than two children.
place_window() {
    local wid="$1" ws layout
    IFS='|' read -r ws layout < <(aerospace list-windows --all --format '%{window-id}|%{workspace}|%{window-parent-container-layout}' |
        awk -F'|' -v id="$wid" '$1 == id { print $2 "|" $3 }')
    [ -z "$ws" ] || [ "$layout" = "floating" ] && return
    handle_builtin "$ws" && return

    aerospace layout --workspace "$ws" --root h_tiles
    if [ "$(root_children "$ws")" -gt 2 ] &&
        [ "$(aerospace list-windows --all --format '%{window-id}|%{window-parent-container-layout}' |
            awk -F'|' -v id="$wid" '$1 == id { print $2 }')" = "h_tiles" ]; then
        aerospace join-with --window-id "$wid" left 2>/dev/null ||
            aerospace join-with --window-id "$wid" right
    fi
    make_columns_accordion "$ws"
}

# Full rebuild: split all windows into two columns (only if there are more than two).
rebuild() {
    local ws="$1"
    handle_builtin "$ws" && return

    aerospace layout --workspace "$ws" --root h_tiles
    if [ "$(root_children "$ws")" -gt 2 ]; then
        aerospace flatten-workspace-tree --workspace "$ws"
        aerospace layout --workspace "$ws" --root h_tiles
        local -a ids=()
        local id
        while read -r id; do ids+=("$id"); done < <(tiled_windows "$ws" | cut -d'|' -f1)
        local n=${#ids[@]} left i
        left=$(((n + 1) / 2))
        # ids[1..left-1] join the first window's column; ids[left+1..] join ids[left]'s.
        for ((i = 1; i < n; i++)); do
            [ "$i" -eq "$left" ] && continue
            aerospace join-with --window-id "${ids[$i]}" left
        done
    fi
    make_columns_accordion "$ws"
}

case "$1" in
    --window) place_window "$2" ;;
    --focused) place_window "$(aerospace list-windows --focused --format '%{window-id}')" ;;
    --reset)
        ws=$(aerospace list-workspaces --focused)
        aerospace flatten-workspace-tree --workspace "$ws"
        rebuild "$ws"
        ;;
    *)
        [ "$#" -eq 0 ] && set -- $(aerospace list-workspaces --monitor all --visible)
        for ws in "$@"; do rebuild "$ws"; done
        ;;
esac
