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
