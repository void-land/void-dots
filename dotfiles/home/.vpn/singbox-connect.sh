#!/usr/bin/env bash
# singbox-connect.sh — Interactive proxy-only sing-box runner (uses singbox-lib.sh)
#
# Runs sing-box profiles strictly in proxy mode (never TUN mode). Any `tun`
# inbound in the chosen config is stripped automatically; if no proxy inbound
# remains, a fallback `mixed` proxy inbound (default 127.0.0.1:2080) is injected.
#
# Usage:
#   singbox-connect.sh [options]
#
# Options:
#   -d, --dir DIR       Directory containing .json configs
#                       (default: ~/.vpn/singbox-servers)
#   -c, --config CONF   Skip interactive prompt; run this config directly
#                       (index, name inside DIR, or path to any .json file)
#   -p, --port PORT     Override proxy listen port (also fallback port for tun-only configs)
#   -a, --address ADDR  Override proxy listen address (fallback default: 127.0.0.1)
#   -D, --workdir DIR   Working directory forwarded to sing-box (-D)
#   -s, --sudo          Always run sing-box with sudo
#       --no-sudo       Never run sing-box with sudo
#       --no-check      Skip `sing-box check` validation before running
#   -e, --extra ARGS    Extra arguments forwarded verbatim to `sing-box run`
#   -l, --list          List available profiles and exit
#   -h, --help          Show this help
#
# Environment variables (lower priority than flags):
#   SINGBOX_CONFIG_DIR, SINGBOX_BIN, SINGBOX_EXTRA_ARGS, SINGBOX_USE_SUDO,
#   SINGBOX_CHECK_CONFIG, SINGBOX_PROXY_LISTEN, SINGBOX_PROXY_PORT,
#   SINGBOX_FALLBACK_LISTEN, SINGBOX_FALLBACK_PORT, SINGBOX_WORK_DIR
#
# Examples:
#   # Interactive selection from ~/.vpn/singbox-servers
#   singbox-connect.sh
#
#   # List available profiles with their proxy endpoints
#   singbox-connect.sh -l
#
#   # Non-interactive — run a specific profile by name or path
#   singbox-connect.sh -c shelter-2.189.86.42
#   singbox-connect.sh -c ~/Downloads/profile.json -p 2080

set -euo pipefail

# ---------------------------------------------------------------------------
# Locate and source the library (same directory as this script)
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
LIB_FILE="$SCRIPT_DIR/singbox-lib.sh"

if [[ ! -f "$LIB_FILE" ]]; then
	echo "ERROR: Cannot find singbox-lib.sh alongside this script ($SCRIPT_DIR)." >&2
	exit 1
fi

# shellcheck source-path=SCRIPTDIR
# shellcheck source=./singbox-lib.sh
source "$LIB_FILE"

# ---------------------------------------------------------------------------
# Parse flags
# ---------------------------------------------------------------------------
_direct_config=""
_list_only=false

usage() {
	sed -n '/^# Usage/,/^[^#]/p' "$0" | grep '^#' | sed 's/^# \{0,1\}//'
	exit 0
}

while (($# > 0)); do
	case "$1" in
	-d | --dir)
		[[ $# -ge 2 ]] || {
			echo "ERROR: $1 requires an argument." >&2
			exit 1
		}
		SINGBOX_CONFIG_DIR="$2"
		shift 2
		;;
	--dir=*)
		SINGBOX_CONFIG_DIR="${1#--dir=}"
		shift
		;;
	-c | --config)
		[[ $# -ge 2 ]] || {
			echo "ERROR: $1 requires an argument." >&2
			exit 1
		}
		_direct_config="$2"
		shift 2
		;;
	--config=*)
		_direct_config="${1#--config=}"
		shift
		;;
	-p | --port)
		[[ $# -ge 2 ]] || {
			echo "ERROR: $1 requires an argument." >&2
			exit 1
		}
		SINGBOX_PROXY_PORT="$2"
		shift 2
		;;
	--port=*)
		SINGBOX_PROXY_PORT="${1#--port=}"
		shift
		;;
	-a | --address)
		[[ $# -ge 2 ]] || {
			echo "ERROR: $1 requires an argument." >&2
			exit 1
		}
		SINGBOX_PROXY_LISTEN="$2"
		shift 2
		;;
	--address=*)
		SINGBOX_PROXY_LISTEN="${1#--address=}"
		shift
		;;
	-D | --workdir)
		[[ $# -ge 2 ]] || {
			echo "ERROR: $1 requires an argument." >&2
			exit 1
		}
		SINGBOX_WORK_DIR="$2"
		shift 2
		;;
	--workdir=*)
		SINGBOX_WORK_DIR="${1#--workdir=}"
		shift
		;;
	-s | --sudo)
		SINGBOX_USE_SUDO="true"
		shift
		;;
	--no-sudo)
		SINGBOX_USE_SUDO="false"
		shift
		;;
	--no-check)
		SINGBOX_CHECK_CONFIG="false"
		shift
		;;
	-e | --extra)
		[[ $# -ge 2 ]] || {
			echo "ERROR: $1 requires an argument." >&2
			exit 1
		}
		SINGBOX_EXTRA_ARGS="$2"
		shift 2
		;;
	--extra=*)
		SINGBOX_EXTRA_ARGS="${1#--extra=}"
		shift
		;;
	-l | --list)
		_list_only=true
		shift
		;;
	-h | --help)
		usage
		;;
	-*)
		echo "ERROR: Unknown option $1. Run with -h for help." >&2
		exit 1
		;;
	*)
		if [[ -z "$_direct_config" ]]; then
			_direct_config="$1"
			shift
		else
			echo "ERROR: Unexpected argument: $1" >&2
			exit 1
		fi
		;;
	esac
done

export SINGBOX_CONFIG_DIR SINGBOX_EXTRA_ARGS SINGBOX_USE_SUDO SINGBOX_CHECK_CONFIG \
	SINGBOX_PROXY_LISTEN SINGBOX_PROXY_PORT SINGBOX_WORK_DIR

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
if [[ "$_list_only" == true ]]; then
	singbox_load_configs
	singbox_list_configs
	exit 0
fi

if [[ -n "$_direct_config" && -f "$_direct_config" ]]; then
	singbox_run "$_direct_config"
	exit
fi

singbox_load_configs

if [[ -n "$_direct_config" ]]; then
	if ! resolved="$(singbox_resolve_config "$_direct_config")"; then
		echo "ERROR: Config not found: $_direct_config" >&2
		exit 1
	fi
	singbox_run "$resolved"
else
	singbox_list_configs
	selected="$(singbox_select_config)"
	singbox_run "$selected"
fi
