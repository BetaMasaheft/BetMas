#!/usr/bin/env bats

# docker/nginx.conf became a full main config in #231 (worker_processes /
# events / http wrapper). Compose must mount it at /etc/nginx/nginx.conf,
# not conf.d/default.conf. Run: bats test/nginx-config.bats
# Needs only docker and network access to pull nginx:1.27-alpine.

CONF="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/docker/nginx.conf"
IMAGE=nginx:1.27-alpine

@test "docker/nginx.conf is a valid main nginx config" {
	# proxy_pass http://betmas:… is resolved at -t time; stub the compose
	# service name so a standalone container can validate the file.
	run docker run --rm \
		--add-host betmas:127.0.0.1 \
		-v "$CONF:/etc/nginx/nginx.conf:ro" \
		"$IMAGE" nginx -t
	[ "$status" -eq 0 ]
}

@test "docker/nginx.conf is not a valid conf.d fragment" {
	# Guards against reverting the compose mount to conf.d/default.conf.
	run docker run --rm -v "$CONF:/etc/nginx/conf.d/default.conf:ro" "$IMAGE" nginx -t
	[ "$status" -ne 0 ]
	[[ "$output" == *"worker_processes"*"not allowed here"* ]] ||
		[[ "$output" == *"is not allowed here"* ]]
}

@test "docker/nginx.conf rate-limits verified clients by IP" {
	# Cookie gate alone is forgeable; per-IP zones must exist for abort-storm deterrence.
	run grep -E 'limit_req_zone \$binary_remote_addr zone=perip:' "$CONF"
	[ "$status" -eq 0 ]
	run grep -E 'limit_req_zone \$binary_remote_addr zone=perip_heavy:' "$CONF"
	[ "$status" -eq 0 ]
	run grep -E 'limit_conn_zone \$binary_remote_addr zone=perip_conn:' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'location ^~ /manuscripts/' "$CONF"
	[ "$status" -eq 0 ]
}

@test "core compose does not publish eXist on the host" {
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	# :8082 belongs only in docker-compose.dev.yml and must bind loopback only
	if grep -E '8082:8080' "$ROOT/docker-compose.yml"; then
		return 1
	fi
	grep -E '127\.0\.0\.1:8082:8080' "$ROOT/docker-compose.dev.yml"
	grep -E '^networks:' "$ROOT/docker-compose.yml"
	grep -E 'mem_limit:' "$ROOT/docker-compose.yml"
}

@test "docker/nginx.conf splits /api/ between BetMasWeb and BetMasApi" {
	# Exact-match Web routes must not fall through to the Api catch-all.
	run grep -F 'location = /api/collatex' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'location = /api/idlookup' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'location = /api/lists/canonicaltaxonomy.xml' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'proxy_pass http://betmas:8080/exist/apps/BetMasApi/api/' "$CONF"
	[ "$status" -eq 0 ]
	# Dead openapi package must stay out of compose.
	if grep -E 'location /openapi/' "$CONF"; then
		return 1
	fi
}

@test "docker/nginx.conf routes Dillmann and Guidelines to their apps" {
	run grep -F 'location /Dillmann/' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'proxy_pass http://betmas:8080/exist/apps/gez-en/' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'location /Guidelines/' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'proxy_pass http://betmas:8080/exist/apps/guidelines/' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'proxy_cookie_path /exist/apps/gez-en /' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'proxy_cookie_path /exist/apps/guidelines /' "$CONF"
	[ "$status" -eq 0 ]
}

@test "docker/nginx.conf hardens /exist/ backend (blocks REST, gates status on token, disables cache)" {
	run grep -F 'location ~* ^/exist/(rest|servlet)(/|$)' "$CONF"
	[ "$status" -eq 0 ]
	run grep -F 'block_tokenless_status' "$CONF"
	[ "$status" -eq 0 ]
	# Extract the `location /exist/ { ... }` block and ensure caching is off.
	block=$(awk '/^[[:space:]]*location \/exist\/ \{/{f=1} f{print} f && /^[[:space:]]*\}/{exit}' "$CONF")
	grep -qF 'proxy_cache off;' <<<"$block"
	! grep -qF 'proxy_cache my_cache' <<<"$block"
	grep -qF 'include /etc/nginx/exist-allowlist*.conf;' <<<"$block"
	grep -qF 'if ($block_tokenless_status) { return 403; }' <<<"$block"
	run grep -F 'include /etc/nginx/exist-realip*.conf;' "$CONF"
	[ "$status" -eq 0 ]
}

@test "exist allowlist entrypoint defaults to allow all when EXIST_ALLOW_CIDRS is unset" {
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	SCRIPT="$ROOT/docker/nginx-entrypoint/15-exist-allowlist.sh"
	[ -x "$SCRIPT" ]
	run docker run --rm \
		--add-host betmas:127.0.0.1 \
		-v "$CONF:/etc/nginx/nginx.conf:ro" \
		-v "$SCRIPT:/docker-entrypoint.d/15-exist-allowlist.sh:ro" \
		"$IMAGE" sh -c '/docker-entrypoint.d/15-exist-allowlist.sh && cat /etc/nginx/exist-allowlist.conf && nginx -t'
	[ "$status" -eq 0 ]
	grep -qF 'allow all;' <<<"$output"
	! grep -qF 'deny all;' <<<"$output"
}

@test "exist allowlist entrypoint restricts /exist/ by CIDR and real_ip when configured" {
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	SCRIPT="$ROOT/docker/nginx-entrypoint/15-exist-allowlist.sh"
	[ -x "$SCRIPT" ]
	run docker run --rm \
		--add-host betmas:127.0.0.1 \
		-e EXIST_ALLOW_CIDRS='127.0.0.1, ::1, 134.100.0.0/16' \
		-e EXIST_REAL_IP_FROM='127.0.0.1, 172.16.0.0/12' \
		-v "$CONF:/etc/nginx/nginx.conf:ro" \
		-v "$SCRIPT:/docker-entrypoint.d/15-exist-allowlist.sh:ro" \
		"$IMAGE" sh -c '/docker-entrypoint.d/15-exist-allowlist.sh && cat /etc/nginx/exist-allowlist.conf && cat /etc/nginx/exist-realip.conf && nginx -t'
	[ "$status" -eq 0 ]
	grep -qF 'allow 127.0.0.1;' <<<"$output"
	grep -qF 'allow ::1;' <<<"$output"
	grep -qF 'allow 134.100.0.0/16;' <<<"$output"
	grep -qF 'deny all;' <<<"$output"
	grep -qF 'set_real_ip_from 172.16.0.0/12;' <<<"$output"
	grep -qF 'real_ip_header X-Forwarded-For;' <<<"$output"
}

@test "exist allowlist entrypoint rejects malformed CIDR values" {
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	SCRIPT="$ROOT/docker/nginx-entrypoint/15-exist-allowlist.sh"
	[ -x "$SCRIPT" ]
	run docker run --rm \
		-e EXIST_ALLOW_CIDRS='127.0.0.1; allow all' \
		-v "$SCRIPT:/docker-entrypoint.d/15-exist-allowlist.sh:ro" \
		"$IMAGE" /docker-entrypoint.d/15-exist-allowlist.sh
	[ "$status" -ne 0 ]
}

@test "live nginx enforces /exist/ allowlist, blocks REST, and gates /exist/status on token" {
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	SCRIPT="$ROOT/docker/nginx-entrypoint/15-exist-allowlist.sh"
	[ -x "$SCRIPT" ]
	# Start nginx inside a one-shot container with no betmas upstream:
	# - Denied requests return 403 immediately at nginx.
	# - Allowed /exist/apps/ and tokenized Monex /exist/status requests pass
	#   nginx ACL and hit missing betmas -> 502 (not 403).
	run docker run --rm \
		--add-host betmas:127.0.0.1 \
		-e EXIST_ALLOW_CIDRS='134.100.0.0/16' \
		-e EXIST_REAL_IP_FROM='127.0.0.1' \
		-v "$CONF:/etc/nginx/nginx.conf:ro" \
		-v "$ROOT/docker/html:/etc/nginx/html:ro" \
		-v "$SCRIPT:/docker-entrypoint.d/15-exist-allowlist.sh:ro" \
		"$IMAGE" sh -c '
			/docker-entrypoint.d/15-exist-allowlist.sh
			nginx 2>/dev/null
			sleep 0.3
			req() {
				curl -s -o /dev/null -w "%{http_code}" -H "X-Forwarded-For: $2" "http://127.0.0.1$1"
			}
			echo "DENIED_EXIST=$(req /exist/apps/dashboard/ 203.0.113.9)"
			echo "ALLOWED_EXIST=$(req /exist/apps/dashboard/ 134.100.1.5)"
			echo "ALLOWED_REST=$(req /exist/rest/db 134.100.1.5)"
			echo "ALLOWED_STATUS_NO_TOKEN=$(req "/exist/status?c=instances" 134.100.1.5)"
			echo "ALLOWED_STATUS_WITH_TOKEN=$(req "/exist/status?c=instances&token=monex-test" 134.100.1.5)"
			echo "DENIED_STATUS_WITH_TOKEN=$(req "/exist/status?c=instances&token=monex-test" 203.0.113.9)"
		'
	[ "$status" -eq 0 ]
	grep -qF 'DENIED_EXIST=403' <<<"$output"
	grep -qF 'ALLOWED_EXIST=502' <<<"$output"
	grep -qF 'ALLOWED_REST=403' <<<"$output"
	grep -qF 'ALLOWED_STATUS_NO_TOKEN=403' <<<"$output"
	grep -qF 'ALLOWED_STATUS_WITH_TOKEN=502' <<<"$output"
	grep -qF 'DENIED_STATUS_WITH_TOKEN=403' <<<"$output"
}

@test "docker-compose.yml wires exist allowlist entrypoint and env vars" {
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	grep -F '15-exist-allowlist.sh:/docker-entrypoint.d/15-exist-allowlist.sh:ro' "$ROOT/docker-compose.yml"
	grep -F 'EXIST_ALLOW_CIDRS' "$ROOT/docker-compose.yml"
	grep -F 'EXIST_REAL_IP_FROM' "$ROOT/docker-compose.yml"
}
