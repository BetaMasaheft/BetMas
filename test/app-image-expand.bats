#!/usr/bin/env bats

# App-image contracts for expand consumers (expanded re-expand CI, etc.).
# Asserted against the published betamasaheft image here — not re-checked in
# every consumer workflow.
#
# Run: npm run test:app-image
# Requires: betmas healthy with host :8082 — use the dev overlay:
#   COMPOSE_FILE=docker-compose.yml:docker-compose.dev.yml docker compose up -d betmas

EXIST_REST="${EXIST_REST:-http://localhost:8082/exist/rest/db/}"

query() {
	curl -fsS -u admin: --get "$EXIST_REST" \
		--data-urlencode "_query=$1" \
		--data-urlencode '_wrap=no'
}

@test "EthioStudies biblStruct cache is non-empty" {
	count=$(query 'count(collection("/db/apps/EthioStudies")//*[local-name()="biblStruct"])')
	[[ "$count" =~ ^[1-9][0-9]*$ ]]
}

@test "BetMasWeb ships batchExpand.xqm" {
	run query '"batchExpand.xqm" = xmldb:get-child-resources("/db/apps/BetMasWeb/modules")'
	[ "$output" = "true" ]
}

@test "BetMasWeb ships makeExpand.xql" {
	run query '"makeExpand.xql" = xmldb:get-child-resources("/db/apps/BetMasWeb/modules")'
	[ "$output" = "true" ]
}

@test "catalogs institutions.xml is non-empty (Phase 5 app-image bake)" {
	count=$(query 'count(doc("/db/apps/catalogs/institutions.xml")//*[local-name()="item"])')
	[[ "$count" =~ ^[1-9][0-9]*$ ]]
}

@test "catalogs labels.xml is non-empty (Phase 5 app-image bake)" {
	count=$(query 'count(doc("/db/apps/catalogs/labels.xml")//*[local-name()="item"])')
	[[ "$count" =~ ^[1-9][0-9]*$ ]]
}

@test "catalogs collection.xconf is installed under system config" {
	run query 'doc-available("/db/system/config/db/apps/catalogs/collection.xconf")'
	[ "$output" = "true" ]
}

@test "eXist conf.xml configures watchdog query-timeout to 125000 ms (BetMas#271)" {
	run query 'string(parse-xml(file:read("/exist/etc/conf.xml"))//watchdog/@query-timeout)'
	[ "$status" -eq 0 ]
	[ "$output" = "125000" ]
}

@test "XQueryWatchDog terminates a query exceeding exist:timeout (BetMas#271)" {
	body=$(curl -sS -u admin: -w "\n%{http_code}" --max-time 10 --get "$EXIST_REST" \
		--data-urlencode '_query=declare option exist:timeout "1000"; for $i in 1 to 100 return util:wait(100)' \
		--data-urlencode '_wrap=no')
	code=$(printf '%s\n' "$body" | tail -n 1)
	[ "$code" -eq 400 ]
	printf '%s\n' "$body" | grep -qE 'exceeded the predefined timeout|EXXQDY0002|watchdog'
}

@test "positive exist:timeout option allows a query to complete (BetMas#271)" {
	run query 'declare option exist:timeout "5000"; let $_ := util:wait(1200) return "ok"'
	[ "$status" -eq 0 ]
	[ "$output" = "ok" ]
}
