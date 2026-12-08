#!/usr/bin/env bats

# Static configuration contracts for the eXist XQuery watchdog (BetMas#271):
#   1. docker/conf.xml enables a finite positive query-timeout aligned above
#      nginx's max public proxy_read_timeout (120s -> 125000ms).
#   2. docker/app.Dockerfile copies docker/conf.xml into /exist/etc/conf.xml
#      before running generate_artifacts.xq so app-image builds pick up conf.xml
#      updates immediately and exercise the script's exist:timeout override.
#   3. Long-running batch/admin XQuery scripts declare a positive exist:timeout
#      (never "-1", which eXist's XQueryWatchDog.setTimeoutFromOption treats as
#      0 ms immediate expiry).
#
# Run: npm run test:watchdog-config

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

BATCH_SCRIPTS=(
	"scripts/catalogs/generate_artifacts.xq"
	"db/apps/BetMasService/modules/makeExpand.xql"
	"db/apps/BetMasService/modules/makeRDF.xql"
	"db/apps/BetMasService/modules/makeRDFBMD.xql"
	"db/apps/BetMasService/modules/makeRDFsubcollection.xql"
	"db/apps/BetMasService/modules/reindex.xq"
	"db/apps/BetMasService/modules/permissions.xql"
	"db/apps/BetMasService/modules/chmod.xql"
	"db/apps/BetMasService/modules/clavis-list-file.xql"
	"db/apps/BetMasService/modules/makeFormattedBiblio.xql"
	"db/apps/BetMasService/modules/textpartstitles.xql"
	"db/apps/parser/reindex.xq"
)

@test "docker/conf.xml configures watchdog query-timeout to 125000 ms" {
	run grep -E '<watchdog[^>]*query-timeout="125000"' "$REPO_ROOT/docker/conf.xml"
	[ "$status" -eq 0 ]
}

@test "docker/conf.xml does not leave watchdog query-timeout disabled (-1)" {
	run grep -E '<watchdog[^>]*query-timeout="-1"' "$REPO_ROOT/docker/conf.xml"
	[ "$status" -ne 0 ]
}

@test "docker/app.Dockerfile copies docker/conf.xml before generate_artifacts.xq" {
	copy_line=$(grep -nE '^COPY[[:space:]]+docker/conf\.xml[[:space:]]+/exist/etc/conf\.xml' "$REPO_ROOT/docker/app.Dockerfile" | head -n 1 | cut -d: -f1)
	gen_line=$(grep -nF '/tmp/generate_artifacts.xq' "$REPO_ROOT/docker/app.Dockerfile" | tail -n 1 | cut -d: -f1)
	[ -n "$copy_line" ]
	[ -n "$gen_line" ]
	[ "$copy_line" -lt "$gen_line" ]
}

@test "all batch scripts declare a positive numeric exist:timeout (never -1)" {
	for rel in "${BATCH_SCRIPTS[@]}"; do
		file="$REPO_ROOT/$rel"
		[ -f "$file" ]
		timeout_val=$(sed -nE 's/.*declare[[:space:]]+option[[:space:]]+exist:timeout[[:space:]]+"([^"]+)".*/\1/p' "$file" | head -n 1)
		if [ -z "$timeout_val" ]; then
			echo "Missing exist:timeout in $rel"
			return 1
		fi
		if ! printf '%s\n' "$timeout_val" | grep -qE '^[1-9][0-9]*$'; then
			echo "Non-positive exist:timeout ($timeout_val) in $rel"
			return 1
		fi
		if [ "$timeout_val" -lt 600000 ]; then
			echo "exist:timeout too small ($timeout_val ms) in $rel"
			return 1
		fi
	done
}
