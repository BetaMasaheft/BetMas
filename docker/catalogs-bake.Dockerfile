# syntax=docker/dockerfile:1
# Experimental: labels/institutions bake as its own image (data + Web + generate).
#
# Produces ghcr.io/betamasaheft/betmas-catalogs — a betmas-data derivative that
# already has /db/apps/catalogs/labels.xml + institutions.xml. App builds can
# FROM this image and skip generate_artifacts (see GENERATE_FILE on app.Dockerfile).
#
# Local:
#   docker build -f docker/catalogs-bake.Dockerfile -t betmas-catalogs:local .
#
# Not wired into automatic release-expanded publish yet (exp/catalogs-bake-decouple).

ARG BETMAS_DATA_IMAGE=ghcr.io/betamasaheft/betmas-data:latest
ARG BUILDER_IMAGE=ghcr.io/eeditiones/builder:latest
ARG BETMASWEB_REF=main

FROM ${BUILDER_IMAGE} AS web

ARG BETMASWEB_REF

ADD https://github.com/BetaMasaheft/BetMasWeb.git#${BETMASWEB_REF} /tmp/BetMasWeb
WORKDIR /tmp/BetMasWeb
RUN ant && mv build/BetMasWeb-*.xar /tmp/BetMasWeb.xar

FROM ${BETMAS_DATA_IMAGE}

ARG BETMASWEB_REF
ARG APP_COMMIT=unpinned
LABEL org.opencontainers.image.source="https://github.com/BetaMasaheft/BetMas" \
	org.opencontainers.image.description="Experimental catalogs bake: labels.xml + institutions.xml on betmas-data" \
	eu.betamasaheft.ref.betmasweb=${BETMASWEB_REF} \
	eu.betamasaheft.ref.catalogs-bake=${APP_COMMIT} \
	eu.betamasaheft.catalogs.bake="labels+institutions"

# Web provides catalog:record-label / full-title for generate_artifacts.xq
COPY --from=web /tmp/BetMasWeb.xar /exist/autodeploy/11-BetMasWeb.xar
COPY scripts/catalogs/generate_artifacts.xq /tmp/generate_artifacts.xq
COPY db/apps/catalogs/collection.xconf /tmp/catalogs-collection.xconf

# Boot once: install Web xar onto the data base
RUN [ "java", "org.exist.start.Main", "client", "--no-gui", "-l", "-u", "admin", "-P", "", "-x", "'HelloWorld!!'" ]

# Full labels/institutions bake (same script as app.Dockerfile)
RUN [ "java", "org.exist.start.Main", "client", "--no-gui", "-l", "-u", "admin", "-P", "", "-F", "/tmp/generate_artifacts.xq" ]
