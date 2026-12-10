#!/usr/bin/env bash
# singbox-lib.sh — Reusable sing-box proxy-only helper library
# Source this file; do not execute it directly.
#
# Runs sing-box profiles strictly in proxy mode (never TUN mode): any `tun`
# inbound in a selected config is stripped into a temporary copy before
# validating and running. If stripping `tun` leaves no proxy inbound
# (mixed/socks/http), a fallback `mixed` proxy inbound is injected.
#
# Usage:
#   source /path/to/singbox-lib.sh
#
# Optional environment variables (set before sourcing or before calling functions):
#   SINGBOX_CONFIG_DIR      — directory containing .json configs
#                             (default: $HOME/.vpn/singbox-servers)
#   SINGBOX_BIN             — sing-box executable (default: sing-box)
#   SINGBOX_EXTRA_ARGS      — extra arguments forwarded verbatim to `sing-box run`
#   SINGBOX_USE_SUDO        — "auto" (default: sudo only if effective port < 1024),
#                             "true" (always sudo), or "false" (never sudo)
#   SINGBOX_CHECK_CONFIG    — "true" (default: validate with `sing-box check`) or "false"
#   SINGBOX_PROXY_LISTEN    — override proxy listen address (empty = keep config)
#   SINGBOX_PROXY_PORT      — override proxy listen port (empty = keep config)
#   SINGBOX_FALLBACK_LISTEN — listen address for injected mixed proxy (default: 127.0.0.1)
#   SINGBOX_FALLBACK_PORT   — listen port for injected mixed proxy (default: 2080)
#   SINGBOX_WORK_DIR        — optional working directory passed via `sing-box -D`

# Guard against being executed instead of sourced.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	echo "ERROR: singbox-lib.sh must be sourced, not executed." >&2
	echo "  source $(basename "${BASH_SOURCE[0]}")" >&2
	exit 1
fi

# ---------------------------------------------------------------------------
# Internal state
# ---------------------------------------------------------------------------
declare -a _SINGBOX_CONFIG_FILES=()
_SINGBOX_LOADED_DIR=""
_SINGBOX_TEMP_CONFIG_FILE=""

# ---------------------------------------------------------------------------
# _singbox_cleanup
#   Remove the temporary filtered config file if we created one.
# ---------------------------------------------------------------------------
_singbox_cleanup() {
	if [[ -n "$_SINGBOX_TEMP_CONFIG_FILE" && -f "$_SINGBOX_TEMP_CONFIG_FILE" ]]; then
		rm -f -- "$_SINGBOX_TEMP_CONFIG_FILE"
		_SINGBOX_TEMP_CONFIG_FILE=""
	fi
}

# ---------------------------------------------------------------------------
# _singbox_read_json <config_file>
#   Emit strict JSON for <config_file> to stdout. Uses `sing-box format` if
#   plain JSON parsing fails (e.g. JSONC comments / trailing commas).
# ---------------------------------------------------------------------------
_singbox_read_json() {
	local config_file="$1"
	local bin="${SINGBOX_BIN:-sing-box}"

	if command -v jq &>/dev/null && jq -e . "$config_file" >/dev/null 2>&1; then
		cat "$config_file"
		return 0
	fi

	if command -v "$bin" &>/dev/null; then
		"$bin" format -c "$config_file" 2>/dev/null && return 0
	fi

	cat "$config_file"
}

# ---------------------------------------------------------------------------
# _singbox_describe_config <config_file>
#   Print a short summary of inbounds for display in the config picker.
# ---------------------------------------------------------------------------
_singbox_describe_config() {
	local config_file="$1"
	local fallback_listen="${SINGBOX_PROXY_LISTEN:-${SINGBOX_FALLBACK_LISTEN:-127.0.0.1}}"
	local fallback_port="${SINGBOX_PROXY_PORT:-${SINGBOX_FALLBACK_PORT:-2080}}"
	local summary=""

	if command -v jq &>/dev/null; then
		summary="$(
			_singbox_read_json "$config_file" | jq -r \
				--arg fl "$fallback_listen" \
				--arg fp "$fallback_port" '
				(.inbounds // []) as $inbs
				| ($inbs | map(select(.type == "tun")) | length) as $tuns
				| ($inbs | map(select(.type == "mixed" or .type == "socks" or .type == "http"))) as $proxies
				| ($proxies | map(
					"\(.type) \(.listen // "0.0.0.0"):\(.listen_port // "?")"
				  )) as $pdesc
				| if ($pdesc | length) > 0 and $tuns > 0 then
					($pdesc | join(", ")) + "; tun stripped"
				  elif ($pdesc | length) > 0 then
					($pdesc | join(", "))
				  elif $tuns > 0 then
					"tun -> fallback mixed \($fl):\($fp)"
				  else
					"no proxy inbound -> fallback mixed \($fl):\($fp)"
				  end
			' 2>/dev/null || true
		)"
	elif command -v python3 &>/dev/null; then
		summary="$(
			_singbox_read_json "$config_file" | python3 -c '
import json, sys
fl, fp = sys.argv[1], sys.argv[2]
try:
    cfg = json.load(sys.stdin)
except Exception:
    sys.exit(0)
inbs = cfg.get("inbounds") or []
tuns = sum(1 for i in inbs if i.get("type") == "tun")
proxies = [i for i in inbs if i.get("type") in ("mixed", "socks", "http")]
pdesc = [f"{i[\"type\"]} {i.get(\"listen\", \"0.0.0.0\")}:{i.get(\"listen_port\", \"?\")}" for i in proxies]
if pdesc and tuns:
    print(", ".join(pdesc) + "; tun stripped")
elif pdesc:
    print(", ".join(pdesc))
elif tuns:
    print(f"tun -> fallback mixed {fl}:{fp}")
else:
    print(f"no proxy inbound -> fallback mixed {fl}:{fp}")
' "$fallback_listen" "$fallback_port" 2>/dev/null || true
		)"
	fi

	printf '%s' "$summary"
}

# ---------------------------------------------------------------------------
# _singbox_display_name <full_path>
#   Return path relative to _SINGBOX_LOADED_DIR (or basename if outside it).
# ---------------------------------------------------------------------------
_singbox_display_name() {
	local full_path="$1"
	if [[ -n "$_SINGBOX_LOADED_DIR" && "$full_path" == "$_SINGBOX_LOADED_DIR"/* ]]; then
		printf '%s' "${full_path#"$_SINGBOX_LOADED_DIR"/}"
	else
		basename "$full_path"
	fi
}

# ---------------------------------------------------------------------------
# singbox_load_configs [dir]
#   Populate _SINGBOX_CONFIG_FILES from DIR (defaults to SINGBOX_CONFIG_DIR).
#   Returns 0 on success, 1 if no files found.
# ---------------------------------------------------------------------------
singbox_load_configs() {
	local dir="${1:-${SINGBOX_CONFIG_DIR:-$HOME/.vpn/singbox-servers}}"
	dir="${dir%/}"

	if [[ ! -d "$dir" ]]; then
		echo "ERROR: Config directory not found: $dir" >&2
		return 1
	fi

	_SINGBOX_LOADED_DIR="$dir"
	mapfile -t _SINGBOX_CONFIG_FILES < <(find "$dir" -type f -name "*.json" | sort)

	if [[ ${#_SINGBOX_CONFIG_FILES[@]} -eq 0 ]]; then
		echo "ERROR: No .json config files found in $dir" >&2
		return 1
	fi
}

# ---------------------------------------------------------------------------
# singbox_list_configs
#   Print a numbered list of loaded .json sing-box configs.
# ---------------------------------------------------------------------------
singbox_list_configs() {
	if [[ ${#_SINGBOX_CONFIG_FILES[@]} -eq 0 ]]; then
		echo "No configs loaded. Call singbox_load_configs first." >&2
		return 1
	fi

	local max_width=0 rel
	for f in "${_SINGBOX_CONFIG_FILES[@]}"; do
		rel="$(_singbox_display_name "$f")"
		((${#rel} > max_width)) && max_width=${#rel}
	done

	echo "Available sing-box profiles (proxy mode):"
	local i=1 summary
	for f in "${_SINGBOX_CONFIG_FILES[@]}"; do
		rel="$(_singbox_display_name "$f")"
		summary="$(_singbox_describe_config "$f")"
		if [[ -n "$summary" ]]; then
			printf "  %2d) %-*s  [%s]\n" "$i" "$max_width" "$rel" "$summary"
		else
			printf "  %2d) %s\n" "$i" "$rel"
		fi
		((i++))
	done
}

# ---------------------------------------------------------------------------
# singbox_resolve_config <query>
#   Resolve a 1-based index, path, relative name, or basename (with/without
#   .json) against _SINGBOX_CONFIG_FILES. Prints full path to stdout.
# ---------------------------------------------------------------------------
singbox_resolve_config() {
	local query="$1"

	if [[ -f "$query" ]]; then
		echo "$query"
		return 0
	fi

	if [[ ${#_SINGBOX_CONFIG_FILES[@]} -eq 0 ]]; then
		return 1
	fi

	# Numeric selection (1..N)
	if [[ "$query" =~ ^[0-9]+$ ]]; then
		if ((query >= 1 && query <= ${#_SINGBOX_CONFIG_FILES[@]})); then
			echo "${_SINGBOX_CONFIG_FILES[$((query - 1))]}"
			return 0
		fi
		return 1
	fi

	local f rel fname
	for f in "${_SINGBOX_CONFIG_FILES[@]}"; do
		rel="$(_singbox_display_name "$f")"
		fname="$(basename "$f")"
		if [[ "$query" == "$f" ||
			"$query" == "$rel" || "$query" == "${rel%.json}" ||
			"$query" == "$fname" || "$query" == "${fname%.json}" ]]; then
			echo "$f"
			return 0
		fi
	done

	return 1
}

# ---------------------------------------------------------------------------
# singbox_select_config [prompt]
#   Interactively prompt the user to pick a config.
#   Prints the full path of the selected file to stdout.
# ---------------------------------------------------------------------------
singbox_select_config() {
	local prompt="${1:-Select a sing-box profile (number or name): }"

	if [[ ${#_SINGBOX_CONFIG_FILES[@]} -eq 0 ]]; then
		echo "ERROR: No configs loaded. Call singbox_load_configs first." >&2
		return 1
	fi

	local input resolved
	while true; do
		if ! read -rp "$prompt" input; then
			echo "" >&2
			return 1
		fi

		[[ -z "$input" ]] && continue

		if resolved="$(singbox_resolve_config "$input")"; then
			echo "$resolved"
			return 0
		fi

		echo "Invalid selection. Please try again." >&2
	done
}

# ---------------------------------------------------------------------------
# _singbox_validate_port <port>
#   Ensure port is an integer between 1 and 65535.
# ---------------------------------------------------------------------------
_singbox_validate_port() {
	local port="$1"
	if ! [[ "$port" =~ ^[0-9]+$ ]] || ((port < 1 || port > 65535)); then
		echo "ERROR: Invalid port '$port' (expected 1-65535)." >&2
		return 1
	fi
}

# ---------------------------------------------------------------------------
# _singbox_prepare_proxy_config <config_file>
#   Strip any `tun` inbounds, inject a fallback `mixed` proxy inbound if no
#   proxy inbound remains, and apply optional SINGBOX_PROXY_LISTEN/PORT
#   overrides. Sets `_SINGBOX_EFFECTIVE_CONFIG` (and `_SINGBOX_TEMP_CONFIG_FILE`
#   when a temporary copy was written).
# ---------------------------------------------------------------------------
_singbox_prepare_proxy_config() {
	local config_file="$1"
	local override_listen="${SINGBOX_PROXY_LISTEN:-}"
	local override_port="${SINGBOX_PROXY_PORT:-}"
	local fallback_listen="${SINGBOX_FALLBACK_LISTEN:-127.0.0.1}"
	local fallback_port="${SINGBOX_FALLBACK_PORT:-2080}"

	[[ -n "$override_port" ]] && { _singbox_validate_port "$override_port" || return 1; }
	_singbox_validate_port "$fallback_port" || return 1

	local raw_json
	raw_json="$(_singbox_read_json "$config_file")"

	local counts="" tun_count=0 proxy_count=0
	if command -v jq &>/dev/null; then
		counts="$(
			printf '%s\n' "$raw_json" | jq -r '
				(.inbounds // []) as $inbs
				| [
					($inbs | map(select(.type == "tun")) | length),
					($inbs | map(select(.type == "mixed" or .type == "socks" or .type == "http")) | length)
				  ] | @tsv
			' 2>/dev/null || true
		)"
	elif command -v python3 &>/dev/null; then
		counts="$(
			printf '%s\n' "$raw_json" | python3 -c '
import json, sys
try:
    cfg = json.load(sys.stdin)
except Exception:
    sys.exit(1)
inbs = cfg.get("inbounds") or []
tuns = sum(1 for i in inbs if i.get("type") == "tun")
proxies = sum(1 for i in inbs if i.get("type") in ("mixed", "socks", "http"))
print(f"{tuns}\t{proxies}")
' 2>/dev/null || true
		)"
	fi

	if [[ -z "$counts" ]]; then
		echo "ERROR: Could not parse JSON config (install jq or python3, and check syntax): $config_file" >&2
		return 1
	fi

	IFS=$'\t' read -r tun_count proxy_count <<<"$counts"

	# No tun inbounds, already has a proxy inbound, and no overrides -> use as-is.
	if ((tun_count == 0 && proxy_count > 0)) && [[ -z "$override_listen" && -z "$override_port" ]]; then
		_SINGBOX_EFFECTIVE_CONFIG="$config_file"
		return 0
	fi

	local tmp
	tmp="$(mktemp --suffix=.json)"
	chmod 600 "$tmp"
	_SINGBOX_TEMP_CONFIG_FILE="$tmp"

	if command -v jq &>/dev/null; then
		printf '%s\n' "$raw_json" | jq \
			--arg listen "$override_listen" \
			--arg port "$override_port" \
			--arg fallback_listen "$fallback_listen" \
			--argjson fallback_port "$fallback_port" '
			.inbounds = ((.inbounds // []) | map(select(.type != "tun")))
			| [.inbounds | to_entries[]
			   | select(.value.type == "mixed" or .value.type == "socks" or .value.type == "http")
			   | .key] as $proxy_idxs
			| if ($proxy_idxs | length) == 0 then
				.inbounds += [{
					type: "mixed",
					tag: (if any(.inbounds[]; .tag == "mixed-in") then "void-mixed-in" else "mixed-in" end),
					listen: (if $listen != "" then $listen else $fallback_listen end),
					listen_port: (if $port != "" then ($port | tonumber) else $fallback_port end)
				}]
			  else
				($proxy_idxs[0]) as $idx
				| (if $listen != "" then .inbounds[$idx].listen = $listen else . end)
				| (if $port != "" then .inbounds[$idx].listen_port = ($port | tonumber) else . end)
			  end
		' >"$tmp" || return 1
	else
		printf '%s\n' "$raw_json" | python3 -c '
import json, sys
listen, port, fl, fp = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
cfg = json.load(sys.stdin)
inbs = [i for i in (cfg.get("inbounds") or []) if i.get("type") != "tun"]
proxy_idxs = [idx for idx, i in enumerate(inbs) if i.get("type") in ("mixed", "socks", "http")]
if not proxy_idxs:
    tag = "void-mixed-in" if any(i.get("tag") == "mixed-in" for i in inbs) else "mixed-in"
    inbs.append({
        "type": "mixed",
        "tag": tag,
        "listen": listen or fl,
        "listen_port": int(port) if port else fp,
    })
else:
    idx = proxy_idxs[0]
    if listen:
        inbs[idx]["listen"] = listen
    if port:
        inbs[idx]["listen_port"] = int(port)
cfg["inbounds"] = inbs
json.dump(cfg, sys.stdout, indent=2)
sys.stdout.write("\n")
' "$override_listen" "$override_port" "$fallback_listen" "$fallback_port" >"$tmp" || return 1
	fi

	if ((tun_count > 0)); then
		echo "NOTE: Stripped $tun_count tun inbound(s) (proxy-only mode)." >&2
	fi
	if ((proxy_count == 0)); then
		local eff_listen="${override_listen:-$fallback_listen}"
		local eff_port="${override_port:-$fallback_port}"
		echo "NOTE: No proxy inbound remained; injected fallback mixed proxy on ${eff_listen}:${eff_port}." >&2
	fi

	_SINGBOX_EFFECTIVE_CONFIG="$tmp"
}

# ---------------------------------------------------------------------------
# _singbox_needs_sudo <effective_config>
#   Return 0 if any effective inbound binds a privileged port (< 1024).
# ---------------------------------------------------------------------------
_singbox_needs_sudo() {
	local config_file="$1"
	local raw_json
	raw_json="$(_singbox_read_json "$config_file")"

	if command -v jq &>/dev/null; then
		printf '%s\n' "$raw_json" | jq -e '
			any((.inbounds // [])[]; (.listen_port // 0) | type == "number" and . > 0 and . < 1024)
		' >/dev/null 2>&1
		return $?
	elif command -v python3 &>/dev/null; then
		printf '%s\n' "$raw_json" | python3 -c '
import json, sys
cfg = json.load(sys.stdin)
for i in (cfg.get("inbounds") or []):
    p = i.get("listen_port")
    if isinstance(p, int) and 0 < p < 1024:
        sys.exit(0)
sys.exit(1)
' >/dev/null 2>&1
		return $?
	fi

	return 1
}

# ---------------------------------------------------------------------------
# _singbox_print_inbounds <effective_config>
#   Display the active proxy inbound endpoints before launching sing-box.
# ---------------------------------------------------------------------------
_singbox_print_inbounds() {
	local config_file="$1"
	local raw_json lines=""
	raw_json="$(_singbox_read_json "$config_file")"

	if command -v jq &>/dev/null; then
		lines="$(
			printf '%s\n' "$raw_json" | jq -r '
				(.inbounds // [])[]
				| "  \(.type)\t\(.listen // "0.0.0.0"):\(.listen_port // "?")"
				  + (if .tag then "\t(\(.tag))" else "" end)
			' 2>/dev/null || true
		)"
	elif command -v python3 &>/dev/null; then
		lines="$(
			printf '%s\n' "$raw_json" | python3 -c '
import json, sys
cfg = json.load(sys.stdin)
for i in (cfg.get("inbounds") or []):
    tag = f"\t({i[\"tag\"]})" if i.get("tag") else ""
    print(f"  {i.get(\"type\", \"?\")}\t{i.get(\"listen\", \"0.0.0.0\")}:{i.get(\"listen_port\", \"?\")}{tag}")
' 2>/dev/null || true
		)"
	fi

	if [[ -n "$lines" ]]; then
		echo "Active proxy inbounds:"
		printf '%s\n' "$lines"
	fi
}

# ---------------------------------------------------------------------------
# singbox_run <config_file>
#   Validate and run sing-box in proxy-only mode using <config_file>.
# ---------------------------------------------------------------------------
singbox_run() {
	local config_file="$1"
	local bin="${SINGBOX_BIN:-sing-box}"

	if [[ -z "$config_file" ]]; then
		echo "ERROR: singbox_run requires a config file path." >&2
		return 1
	fi

	if [[ ! -f "$config_file" ]]; then
		echo "ERROR: Config file not found: $config_file" >&2
		return 1
	fi

	if ! command -v "$bin" &>/dev/null; then
		echo "ERROR: '$bin' is not installed or not in PATH." >&2
		return 1
	fi

	trap '_singbox_cleanup' EXIT

	local _SINGBOX_EFFECTIVE_CONFIG=""
	if ! _singbox_prepare_proxy_config "$config_file"; then
		_singbox_cleanup
		return 1
	fi

	local -a workdir_args=()
	if [[ -n "${SINGBOX_WORK_DIR:-}" ]]; then
		workdir_args=(-D "$SINGBOX_WORK_DIR")
	fi

	if [[ "${SINGBOX_CHECK_CONFIG:-true}" == "true" ]]; then
		if ! "$bin" check "${workdir_args[@]}" -c "$_SINGBOX_EFFECTIVE_CONFIG"; then
			echo "ERROR: sing-box config check failed for $(basename "$config_file")." >&2
			_singbox_cleanup
			return 1
		fi
	fi

	local -a cmd_prefix=()
	local sudo_mode="${SINGBOX_USE_SUDO:-auto}"
	case "$sudo_mode" in
	true)
		((EUID != 0)) && cmd_prefix=(sudo)
		;;
	false) ;;
	auto)
		if ((EUID != 0)) && _singbox_needs_sudo "$_SINGBOX_EFFECTIVE_CONFIG"; then
			echo "NOTE: Config binds a privileged port (< 1024); running with sudo." >&2
			cmd_prefix=(sudo)
		fi
		;;
	*)
		echo "ERROR: Invalid SINGBOX_USE_SUDO value '$sudo_mode' (expected auto, true, or false)." >&2
		_singbox_cleanup
		return 1
		;;
	esac

	echo "Starting sing-box ($(_singbox_display_name "$config_file")) in proxy mode..."
	_singbox_print_inbounds "$_SINGBOX_EFFECTIVE_CONFIG"

	local exit_code=0
	# shellcheck disable=SC2086
	"${cmd_prefix[@]}" "$bin" run \
		"${workdir_args[@]}" \
		-c "$_SINGBOX_EFFECTIVE_CONFIG" \
		${SINGBOX_EXTRA_ARGS:-} || exit_code=$?

	_singbox_cleanup
	return "$exit_code"
}

# ---------------------------------------------------------------------------
# singbox_run_interactive [config_dir]
#   One-shot helper: load configs -> list -> prompt -> run in proxy mode.
# ---------------------------------------------------------------------------
singbox_run_interactive() {
	local dir="${1:-}"
	singbox_load_configs ${dir:+"$dir"} || return 1
	singbox_list_configs
	local selected
	selected="$(singbox_select_config)" || return 1
	singbox_run "$selected"
}
