# syntax=docker/dockerfile:1
# betmas-data: the shared data base image.
#
# eXist + registry dependencies + all data packages + the expanded corpus,
# autodeployed and indexed during the build so containers start in seconds.
# App images layer their xars on top of this (FROM betmas-data); this image
# contains no application code and rebuilds on data-snapshot cadence, not on
# app pushes.
#
# Registry dependency versions are pinned HERE and nowhere else.
#
# Every data package (including expanded, public since 2026-09) builds via
# its own repo's ant build.xml — the same curated xar its own CI produces,
# not a raw zip of the whole checkout.
#
# Data repo refs default to branch names for local builds; the build workflow
# resolves them to commit SHAs for cache correctness and records them as OCI
# labels (docker inspect answers "which data is in this image?").
#
# Local build:
#   docker build -f docker/data.Dockerfile -t betmas-data:local .

ARG EXISTDB_VERSION=release
ARG BUILDER_IMAGE=ghcr.io/eeditiones/builder:latest

# global defaults — stages redeclare bare ARGs to inherit these
ARG WORKS_REF=master
ARG MANUSCRIPTS_REF=master
ARG AUTHORITY_FILES_REF=master
ARG PERSONS_REF=master
ARG PLACES_REF=master
ARG INSTITUTIONS_REF=master
ARG NARRATIVE_REF=master
ARG STUDIES_REF=master
ARG CORPORA_REF=main
ARG BIBLIOGRAPHY_REF=master
ARG TRACES_REF=master
ARG EXPANDED_REF=main

ARG XAR_PACKAGE_NAME=bm-rdf.xar

FROM registry.gitlab.com/claudius-teodorescu/bm-data-service:latest AS rdf-data-builder

ARG WORKS_REF
ARG MANUSCRIPTS_REF
ARG AUTHORITY_FILES_REF
ARG PERSONS_REF
ARG PLACES_REF
ARG INSTITUTIONS_REF
ARG NARRATIVE_REF
ARG STUDIES_REF
ARG CORPORA_REF
ARG BIBLIOGRAPHY_REF
ARG TRACES_REF
ARG EXPANDED_REF
ARG XAR_PACKAGE_NAME

WORKDIR /public

COPY ./docker/rdf-xar /public/rdf-xar

RUN mkdir /public/rdf &&\
    mkdir /public/turtle &&\
    mkdir /public/rdf/authority-files &&\
    mkdir /public/rdf/institutions &&\
    mkdir /public/rdf/manuscripts &&\
    mkdir /public/rdf/narratives &&\
    mkdir /public/rdf/persons &&\
    mkdir /public/rdf/places &&\
    mkdir /public/rdf/studies &&\
    mkdir /public/rdf/works &&\
    mkdir /public/turtle/authority-files &&\
    mkdir /public/turtle/institutions &&\
    mkdir /public/turtle/manuscripts &&\
    mkdir /public/turtle/narratives &&\
    mkdir /public/turtle/persons &&\
    mkdir /public/turtle/places &&\
    mkdir /public/turtle/studies &&\
    mkdir /public/turtle/works

RUN \
    echo "----- Download the archive with expanded data" &&\
    curl -L https://github.com/BetaMasaheft/expanded/archive/refs/heads/main.zip -o /public/main.zip &&\
    echo "----- Unarchive the expanded data" &&\
    unzip -q main.zip &&\
    mv /public/expanded-main /public/expanded-data

RUN \
    echo "----- Process the files in 'authority-files' folder" &&\
    /data-utilities conceptual-mapper /public/rdf-xar/config/authority-files.toml &&\
    /data-utilities rdf-turtle-to-rdf-xml /public/turtle/authority-files/ /public/rdf/authority-files/ &&\
    echo "----- Process the files in 'institutions' folder" &&\
    /data-utilities conceptual-mapper /public/rdf-xar/config/institutions.toml &&\
    /data-utilities rdf-turtle-to-rdf-xml /public/turtle/institutions/ /public/rdf/institutions/ &&\
    echo "----- Process the files in 'manuscripts' folder" &&\
    /data-utilities conceptual-mapper /public/rdf-xar/config/manuscripts.toml &&\
    /data-utilities rdf-turtle-to-rdf-xml /public/turtle/manuscripts/ /public/rdf/manuscripts/ &&\
    echo "----- Process the files in 'narratives' folder" &&\
    /data-utilities conceptual-mapper /public/rdf-xar/config/narratives.toml &&\
    /data-utilities rdf-turtle-to-rdf-xml /public/turtle/narratives/ /public/rdf/narratives/ &&\
    echo "----- Process the files in 'persons' folder" &&\
    /data-utilities conceptual-mapper /public/rdf-xar/config/persons.toml &&\
    /data-utilities rdf-turtle-to-rdf-xml /public/turtle/persons/ /public/rdf/persons/ &&\
    echo "----- Process the files in 'places' folder" &&\
    /data-utilities conceptual-mapper /public/rdf-xar/config/places.toml &&\
    /data-utilities rdf-turtle-to-rdf-xml /public/turtle/places/ /public/rdf/places/

# Remove this when using conceptual-mapper
RUN \
    echo "----- Process the files in 'studies' folder" &&\
    echo "----- Process the files in 'works' folder" &&\
    mkdir -p /public/flat-tei-files &&\
    mkdir -p /public/flat-rdf-files &&\
    /data-utilities unzip-files-to-single-dir "/public/main.zip" "/public/flat-tei-files" config/ scripts/ test/ authority-files/ corpora/ institutions/ manuscripts/ narratives/ persons/ places/  &&\
    saxonb-xslt -s:"/public/flat-tei-files" -o:"/public/flat-rdf-files" -xsl:"/public/rdf-xar/data2rdf.xsl"  &&\
    for file in /public/flat-rdf-files/*.xml ;  do  mv "$file" "${file%.xml}.rdf" ; done &&\
    /data-utilities move-files-to-their-dirs /public/flat-rdf-files /public/rdf
# end of Remove this when using onceptual-mapper

RUN \
    echo "Copy the xar package configuration files" &&\
    cp /public/rdf-xar/expath-pkg.xml /public/rdf &&\
    cp /public/rdf-xar/repo.xml /public/rdf &&\
    echo "Create the xar package" &&\
    cd rdf && zip -rq ../${XAR_PACKAGE_NAME} .


# builder ships JDK (jar doubles as zip), git, curl, ant — no apt needed
FROM ${BUILDER_IMAGE} AS build

ARG WORKS_REF
ARG MANUSCRIPTS_REF
ARG AUTHORITY_FILES_REF
ARG PERSONS_REF
ARG PLACES_REF
ARG INSTITUTIONS_REF
ARG NARRATIVE_REF
ARG STUDIES_REF
ARG CORPORA_REF
ARG BIBLIOGRAPHY_REF
ARG TRACES_REF
ARG EXPANDED_REF
ARG XAR_PACKAGE_NAME

RUN mkdir /tmp/dependencies

COPY --from=rdf-data-builder /public/${XAR_PACKAGE_NAME} /tmp/dependencies

# -- registry dependencies (versions pinned here and nowhere else) --
# autodeploy installs in lexicographic filename order (digits < uppercase <
# lowercase): number every dependency explicitly so libraries install before
# anything that declares them. Data packages follow by name; app xars come in
# the app image on top of an already-installed base.
ARG CRYPTO_VERSION=6.0.1
ARG MONEX_VERSION=4.2.4
ARG ROASTER_VERSION=1.13.1
ARG TUTTLE_VERSION=2.1.0
ARG PUBLIC_REPO=https://exist-db.org/exist/apps/public-repo/public
ADD ${PUBLIC_REPO}/expath-crypto-module-${CRYPTO_VERSION}.xar /tmp/dependencies/00-expath-crypto.xar
ADD ${PUBLIC_REPO}/monex-${MONEX_VERSION}.xar /tmp/dependencies/02-monex.xar
ADD ${PUBLIC_REPO}/roaster-${ROASTER_VERSION}.xar /tmp/dependencies/03-roaster.xar
ADD ${PUBLIC_REPO}/tuttle-${TUTTLE_VERSION}.xar /tmp/dependencies/04-tuttle.xar

# -- lists: data-adjacent (editors, canonical taxonomy) read by apps and expansion --
COPY db/apps/lists /tmp/lists
WORKDIR /tmp/lists
RUN jar cfM0 /tmp/dependencies/lists.xar .

# -- catalogs tree; packaged after expanded is fetched (below) --
COPY db/apps/catalogs /tmp/catalogs
COPY scripts/catalogs/pin_baked_artifacts.sh /tmp/pin_baked_artifacts.sh

# -- data packages --
# Each ADD-from-git checkout is .git-free (BuildKit strips it), so every
# build.xml's own git.revision target falls back to "unknown" commit-id/time
# in its packaged repo.xml — same tradeoff app.Dockerfile already accepts
# for BetMasWeb/BetMasApi/Dillmann/guidelinesApp. The real provenance is the
# resolved commit SHA in this image's eu.betamasaheft.ref.* labels below.
ADD https://github.com/BetaMasaheft/Works.git#${WORKS_REF} /tmp/Works
WORKDIR /tmp/Works
RUN ant && mv build/*.xar /tmp/dependencies/Works.xar

ADD https://github.com/BetaMasaheft/Manuscripts.git#${MANUSCRIPTS_REF} /tmp/Manuscripts
WORKDIR /tmp/Manuscripts
RUN ant && mv build/*.xar /tmp/dependencies/Manuscripts.xar

ADD https://github.com/BetaMasaheft/Authority-Files.git#${AUTHORITY_FILES_REF} /tmp/Authority-Files
WORKDIR /tmp/Authority-Files
RUN ant && mv build/*.xar /tmp/dependencies/Authority-Files.xar

ADD https://github.com/BetaMasaheft/Persons.git#${PERSONS_REF} /tmp/Persons
WORKDIR /tmp/Persons
RUN ant && mv build/*.xar /tmp/dependencies/Persons.xar

ADD https://github.com/BetaMasaheft/Places.git#${PLACES_REF} /tmp/Places
WORKDIR /tmp/Places
RUN ant && mv build/*.xar /tmp/dependencies/Places.xar

ADD https://github.com/BetaMasaheft/Institutions.git#${INSTITUTIONS_REF} /tmp/Institutions
WORKDIR /tmp/Institutions
RUN ant && mv build/*.xar /tmp/dependencies/Institutions.xar

ADD https://github.com/BetaMasaheft/Narrative.git#${NARRATIVE_REF} /tmp/Narrative
WORKDIR /tmp/Narrative
RUN ant && mv build/*.xar /tmp/dependencies/Narrative.xar

ADD https://github.com/BetaMasaheft/Studies.git#${STUDIES_REF} /tmp/Studies
WORKDIR /tmp/Studies
RUN ant && mv build/*.xar /tmp/dependencies/Studies.xar

ADD https://github.com/BetaMasaheft/fonts/releases/download/0.1/bm-fonts.xar /tmp/dependencies

ADD https://github.com/BetaMasaheft/corpora.git#${CORPORA_REF} /tmp/corpora
WORKDIR /tmp/corpora
RUN ant && mv build/*.xar /tmp/dependencies/corpora.xar

ADD https://github.com/BetaMasaheft/bibliography.git#${BIBLIOGRAPHY_REF} /tmp/bibliography
WORKDIR /tmp/bibliography
# bibliography/build.xml's own xar target already whitelists TEI cache +
# citeproc HTML caches (not Pages/CSL/Node) — no need to duplicate that list here.
RUN ant && mv build/*.xar /tmp/dependencies/EthioStudies.xar

ADD https://github.com/BetaMasaheft/traces.git#${TRACES_REF} /tmp/traces
WORKDIR /tmp/traces
RUN ant && mv build/*.xar /tmp/dependencies/traces.xar

# -- expanded corpus (public repo, same ADD-based fetch as everything else) --
ADD https://github.com/BetaMasaheft/expanded.git#${EXPANDED_REF} /tmp/expanded-data
WORKDIR /tmp/expanded-data
RUN ant && mv build/*.xar /tmp/dependencies/expanded.xar

# retired-ids comes from this expanded checkout. bibl-exceptions is a hand
# list, so its pin follows EXPANDED_REF too. place-labels keeps its scan pin.
WORKDIR /tmp/catalogs
RUN chmod +x /tmp/pin_baked_artifacts.sh \
	&& /tmp/pin_baked_artifacts.sh "${EXPANDED_REF}" /tmp/expanded-data /tmp/catalogs \
	&& printf '%s\n' "${EXPANDED_REF}" > expanded-sha.txt \
	&& jar cfM0 /tmp/dependencies/catalogs.xar .


FROM duncdrum/existdb:${EXISTDB_VERSION}

ARG WORKS_REF
ARG MANUSCRIPTS_REF
ARG AUTHORITY_FILES_REF
ARG PERSONS_REF
ARG PLACES_REF
ARG INSTITUTIONS_REF
ARG NARRATIVE_REF
ARG STUDIES_REF
ARG CORPORA_REF
ARG BIBLIOGRAPHY_REF
ARG TRACES_REF
ARG EXPANDED_REF

COPY --from=build /tmp/dependencies/*.xar /exist/autodeploy

# stock duncdrum/existdb conf.xml with the RESTXQ startup trigger dropped
# (BetMas registers no %rest: endpoints). Re-sync from the base image on any
# EXISTDB_VERSION bump — see the header of docker/conf.xml.
COPY docker/conf.xml /exist/etc/conf.xml

# The base image bakes JAVA_TOOL_OPTIONS with -D system properties for
# cacheSize/pool.max that silently win over conf.xml (confirmed via boot log:
# "Configuration value overridden by system property: ..."). Re-assert the
# same values conf.xml sets so the two don't drift — later -D wins, so this
# has to come after the base image's own JAVA_TOOL_OPTIONS in the string.
ENV JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS} -Dorg.exist.db-connection.cacheSize=1024M -Dorg.exist.db-connection.pool.max=200"

# boot once so autodeploy runs and the collection indexes bake into the image
RUN [ "java", "org.exist.start.Main", "client", "--no-gui", "-l", "-u", "admin", "-P", "", "-x", "'HelloWorld!!'" ]

# after the boot so label edits never re-trigger the index bake; overrides the
# identity labels inherited from the parent eXist image
LABEL org.opencontainers.image.title="betmas-data" \
      org.opencontainers.image.url="https://github.com/BetaMasaheft/BetMas" \
      org.opencontainers.image.source="https://github.com/BetaMasaheft/BetMas" \
      org.opencontainers.image.description="BetaMasaheft data base image: eXist + data packages + expanded corpus, indexed" \
      eu.betamasaheft.ref.works=${WORKS_REF} \
      eu.betamasaheft.ref.manuscripts=${MANUSCRIPTS_REF} \
      eu.betamasaheft.ref.authority-files=${AUTHORITY_FILES_REF} \
      eu.betamasaheft.ref.persons=${PERSONS_REF} \
      eu.betamasaheft.ref.places=${PLACES_REF} \
      eu.betamasaheft.ref.institutions=${INSTITUTIONS_REF} \
      eu.betamasaheft.ref.narrative=${NARRATIVE_REF} \
      eu.betamasaheft.ref.studies=${STUDIES_REF} \
      eu.betamasaheft.ref.corpora=${CORPORA_REF} \
      eu.betamasaheft.ref.bibliography=${BIBLIOGRAPHY_REF} \
      eu.betamasaheft.ref.traces=${TRACES_REF} \
      eu.betamasaheft.ref.expanded=${EXPANDED_REF}

EXPOSE 8080
