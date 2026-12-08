#!/usr/bin/env bats

# App-image contracts for expand consumers (expanded re-expand CI, etc.).
# Asserted against the published betamasaheft image here — not re-checked in
# every consumer workflow.
#
# Run: npm run test:app-image
# Requires: betmas healthy with host :8082 — use the dev overlay:
#   COMPOSE_FILE=docker-compose.yml:docker-compose.dev.yml docker compose up -d betmas

EXIST_BASE="${EXIST_BASE:-http://127.0.0.1:8082}"
EXIST_REST="${EXIST_REST:-${EXIST_BASE}/exist/rest/db/}"
EXIST_XMLRPC="${EXIST_XMLRPC:-${EXIST_BASE}/exist/xmlrpc}"

query() {
	EXISTDB_SERVER="${EXIST_BASE}/" EXISTDB_USER=admin EXISTDB_PASS="" \
		xst execute "$1"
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

@test "eXist conf.xml configures watchdog query-timeout to 300000 ms (BetMas#271)" {
	run query 'string(parse-xml(file:read("/exist/etc/conf.xml"))//watchdog/@query-timeout)'
	[ "$status" -eq 0 ]
	[ "$output" = "300000" ]
}

@test "XQueryWatchDog terminates a query exceeding exist:timeout (BetMas#271)" {
	run query 'declare option exist:timeout "1000"; for $i in 1 to 100 return util:wait(100)'
	[ "$status" -ne 0 ]
	printf '%s\n' "$output" | grep -qE 'exceeded the predefined timeout|EXXQDY0002|watchdog'
}

@test "positive exist:timeout option allows a query to complete (BetMas#271)" {
	run query 'declare option exist:timeout "5000"; let $_ := util:wait(1200) return "ok"'
	[ "$status" -eq 0 ]
	[ "$output" = "ok" ]
}

@test "REST ad-hoc XQuery submission is disabled for anon, guest, and admin" {
	code=$(curl -s -o /dev/null -w '%{http_code}' --get "$EXIST_REST" --data-urlencode '_query=1+1')
	[ "$code" = "403" ]
	code=$(curl -s -o /dev/null -w '%{http_code}' -u guest:guest --get "$EXIST_REST" --data-urlencode '_query=1+1')
	[ "$code" = "403" ]
	code=$(curl -s -o /dev/null -w '%{http_code}' -u admin: --get "$EXIST_REST" --data-urlencode '_query=1+1')
	[ "$code" = "403" ]
}

@test "REST XUpdate submission is disabled" {
	code=$(curl -s -o /dev/null -w '%{http_code}' -u admin: \
		-H 'Content-Type: application/xml' \
		-d '<xu:modifications version="1.0" xmlns:xu="http://www.xmldb.org/xupdate"/>' \
		"$EXIST_REST")
	[ "$code" = "403" ]
}

@test "XML-RPC denies anonymous and guest logins (useDefaultUser=false)" {
	body='<?xml version="1.0"?><methodCall><methodName>getVersion</methodName><params/></methodCall>'
	resp=$(curl -fsS -H 'Content-Type: text/xml' -d "$body" "$EXIST_XMLRPC")
	[[ "$resp" == *"prohibited from logging in through XML-RPC"* ]]
	resp=$(curl -fsS -u guest:guest -H 'Content-Type: text/xml' -d "$body" "$EXIST_XMLRPC")
	[[ "$resp" == *"prohibited from logging in through XML-RPC"* ]]
}
