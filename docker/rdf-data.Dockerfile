FROM registry.gitlab.com/claudius-teodorescu/bm-data-service:latest AS rdf-data-builder

ARG XAR_PACKAGE_NAME=bm-rdf-xar

# -- Generate the XAR package for the BM data in RDF format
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
    /data-utilities move-files-to-their-dirs /public/flat-rdf-files /public/rdf &&\
# end of Remove this when using onceptual-mapper

RUN \
    echo "Copy the xar package configuration files" &&\
    cp /public/rdf-xar/expath-pkg.xml /public/rdf &&\
    cp /public/rdf-xar/repo.xml /public/rdf &&\
    echo "Create the xar package" &&\
    cd /public/rdf && zip -rq ../${XAR_PACKAGE_NAME} .

RUN ls -l /public

# sudo docker build --progress=plain -t bm-rdf-data -f ./docker/rdf-data.Dockerfile .
