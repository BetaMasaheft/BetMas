xquery version "3.1";

(:~
 : Experimental app-image stub. Use when BETMAS_DATA_IMAGE already is a
 : catalogs-bake image (labels.xml + institutions.xml present). Fails closed
 : if the bake is missing so a mis-wired build cannot ship an empty title arm.
 :
 : docker build -f docker/app.Dockerfile \
 :   --build-arg BETMAS_DATA_IMAGE=ghcr.io/betamasaheft/betmas-catalogs:… \
 :   --build-arg GENERATE_FILE=skip-generate-if-present.xq \
 :   …
 :)

declare namespace t = "http://www.tei-c.org/ns/1.0";

declare variable $local:catalogs := "/db/apps/catalogs";

if (not(xmldb:collection-available($local:catalogs))) then
	error(xs:QName("gen:NO_CATALOGS"), $local:catalogs || " missing")
else if (not(doc-available($local:catalogs || "/labels.xml"))) then
	error(xs:QName("gen:NO_LABELS"), "labels.xml missing — use catalogs-bake image or GENERATE_FILE=generate_artifacts.xq")
else if (count(doc($local:catalogs || "/labels.xml")//*[@corresp]) eq 0) then
	error(xs:QName("gen:EMPTY_LABELS"), "labels.xml has no @corresp items")
else if (not(doc-available($local:catalogs || "/institutions.xml"))) then
	error(xs:QName("gen:NO_INSTITUTIONS"), "institutions.xml missing — catalogs-bake incomplete")
else
	true()
