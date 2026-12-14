#!/bin/sh
# Generates /etc/nginx/exist-allowlist.conf (and optional exist-realip.conf)
# from environment variables before nginx starts.
#
#   EXIST_ALLOW_CIDRS   Optional comma/space-separated IP/CIDR list permitted to
#                       reach /exist/ (e.g. "127.0.0.1,::1,134.100.0.0/16").
#                       Unset/empty defaults to `allow all;`. Leave unset on
#                       prod/staging where Traefik's ipAllowList already gates
#                       /exist/* before traffic reaches nginx.
#   EXIST_REAL_IP_FROM  Optional comma/space-separated trusted proxy CIDR list
#                       (e.g. "172.16.0.0/12") when enabling EXIST_ALLOW_CIDRS
#                       behind a reverse proxy, so allow/deny evaluates the real
#                       client IP from X-Forwarded-For instead of the proxy IP.
set -eu

ALLOW_OUT="/etc/nginx/exist-allowlist.conf"
REALIP_OUT="/etc/nginx/exist-realip.conf"

validate_cidr() {
	case "$1" in
		""|*[!0-9A-Fa-f.:/]*)
			echo "15-exist-allowlist.sh: invalid IP/CIDR token: $1" >&2
			exit 1
			;;
	esac
	# Require at most one slash with 1-3 digits if present.
	case "$1" in
		*/*/*)
			echo "15-exist-allowlist.sh: invalid CIDR prefix: $1" >&2
			exit 1
			;;
		*/*)
			prefix="${1#*/}"
			case "$prefix" in
				""|*[!0-9]*)
					echo "15-exist-allowlist.sh: non-numeric CIDR prefix: $1" >&2
					exit 1
					;;
			esac
			;;
	esac
}

emit_list() {
	raw=$(printf '%s' "$1" | tr ',' ' ')
	for token in $raw; do
		validate_cidr "$token"
		printf '%s %s;\n' "$2" "$token"
	done
}

allow_raw="${EXIST_ALLOW_CIDRS:-}"
if [ -n "$(printf '%s' "$allow_raw" | tr -d '[:space:],')" ]; then
	{
		echo "# Generated from EXIST_ALLOW_CIDRS"
		emit_list "$allow_raw" "allow"
		echo "deny all;"
	} > "$ALLOW_OUT"
else
	{
		echo "# Default: EXIST_ALLOW_CIDRS unset"
		echo "allow all;"
	} > "$ALLOW_OUT"
fi

realip_raw="${EXIST_REAL_IP_FROM:-}"
if [ -n "$(printf '%s' "$realip_raw" | tr -d '[:space:],')" ]; then
	{
		echo "# Generated from EXIST_REAL_IP_FROM"
		emit_list "$realip_raw" "set_real_ip_from"
		echo "real_ip_header X-Forwarded-For;"
		echo "real_ip_recursive on;"
	} > "$REALIP_OUT"
else
	rm -f "$REALIP_OUT"
fi
