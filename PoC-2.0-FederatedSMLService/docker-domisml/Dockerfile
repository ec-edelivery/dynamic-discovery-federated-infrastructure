#
# DomiSML 5.1 (Spring Boot) docker image for the Federated SML Service PoC.
#
# The image contains only the DomiSML application. The database (PostgreSQL) and
# the DNS server (BIND9) run as separate services (see ../docker-compose.yml).
#

# ---------------------------------------------------------------------------
# Stage 1: download and verify the DomiSML artefacts and the PostgreSQL driver
# ---------------------------------------------------------------------------
FROM alpine:3.22 AS download

ARG DOMISML_VERSION=5.1.0.4
ARG DOMISML_SHA512=28c8814a1077c34fe65686b98d67b760e2c6a11fa99c22ca9e57eade649c196bca38e0c4c2f2555808875fc3e123b9efd87419cc57f9efebe5ac02ecf95f047c
ARG DOMISML_SETUP_SHA512=20508574786322fad5ea8b8fb83771a882cb111ae8190dc911b36645774264bd8a3c93a4d0bcdefa73ca35bec1912f4adfd3a6306af5e3bedd5239e33dc943c3
ARG POSTGRESQL_JDBC_VERSION=42.7.15
ARG POSTGRESQL_JDBC_SHA512=c8de745e92c29cb14fadfa60cf783ecb64d7a36cb2c3eb4adaa8a69edf2ad35a49bf4ec94d522d55a5fa20dc07a92f58a77dc33c453e8c722631245cbfa6d429
ARG EDELIVERY_REPOSITORY=https://ec.europa.eu/digital-building-blocks/artifact/repository/eDelivery/eu/europa/ec/bdmsl
ARG MAVEN_CENTRAL=https://repo1.maven.org/maven2

RUN apk add --no-cache curl unzip

WORKDIR /build
RUN set -eux; \
    curl -fsSL -o domisml-springboot-exec.jar \
        "${EDELIVERY_REPOSITORY}/bdmsl-springboot/${DOMISML_VERSION}/bdmsl-springboot-${DOMISML_VERSION}-exec.jar"; \
    echo "${DOMISML_SHA512}  domisml-springboot-exec.jar" | sha512sum -c -; \
    curl -fsSL -o domisml-setup.zip \
        "${EDELIVERY_REPOSITORY}/bdmsl-webapp/${DOMISML_VERSION}/bdmsl-webapp-${DOMISML_VERSION}-setup.zip"; \
    echo "${DOMISML_SETUP_SHA512}  domisml-setup.zip" | sha512sum -c -; \
    mkdir -p lib; \
    curl -fsSL -o "lib/postgresql-${POSTGRESQL_JDBC_VERSION}.jar" \
        "${MAVEN_CENTRAL}/org/postgresql/postgresql/${POSTGRESQL_JDBC_VERSION}/postgresql-${POSTGRESQL_JDBC_VERSION}.jar"; \
    echo "${POSTGRESQL_JDBC_SHA512}  lib/postgresql-${POSTGRESQL_JDBC_VERSION}.jar" | sha512sum -c -; \
    unzip -q domisml-setup.zip; \
    mkdir -p init; \
    mv bdmsl-webapp-*/database-scripts \
       bdmsl-webapp-*/encriptionPrivateKey.private \
       bdmsl-webapp-*/keystore.jks \
       bdmsl-webapp-*/keystore.p12 \
       bdmsl-webapp-*/truststore.p12 \
       bdmsl-webapp-*/sml-logback.xml \
       init/

# ---------------------------------------------------------------------------
# Stage 2: runtime image (Alpine + Java 21 JRE)
# ---------------------------------------------------------------------------
FROM eclipse-temurin:21-jre-alpine

ARG DOMISML_VERSION=5.1.0.4

LABEL org.opencontainers.image.source="https://github.com/ec-edelivery/dynamic-discovery-federated-infrastructure"
LABEL org.opencontainers.image.version="${DOMISML_VERSION}"
LABEL org.opencontainers.image.title="DomiSML"
LABEL org.opencontainers.image.description="DomiSML (Spring Boot) with PostgreSQL support for the Federated SML Service PoC. For testing and demonstration only."
LABEL org.opencontainers.image.licenses="EUPL-1.2"

ENV DOMISML_VERSION=${DOMISML_VERSION} \
    DOMISML_HOME=/opt/domisml \
    DATA_DIR=/data

# postgresql-client: psql for the database initialization
# bind-tools: dig and nsupdate for troubleshooting the DNS integration
RUN apk add --no-cache postgresql-client bind-tools && \
    addgroup -g 1001 sml && \
    adduser -D -u 1001 -G sml -h ${DOMISML_HOME} -s /bin/sh sml && \
    mkdir -p ${DOMISML_HOME}/lib ${DOMISML_HOME}/init ${DATA_DIR} && \
    chown -R sml:sml ${DOMISML_HOME} ${DATA_DIR}

COPY --from=download --chown=sml:sml /build/domisml-springboot-exec.jar ${DOMISML_HOME}/
COPY --from=download --chown=sml:sml /build/lib/ ${DOMISML_HOME}/lib/
COPY --from=download --chown=sml:sml /build/init/ ${DOMISML_HOME}/init/
COPY --chown=sml:sml resources/template-data.sql ${DOMISML_HOME}/init/
COPY --chmod=755 resources/entrypoint.sh /usr/local/bin/entrypoint.sh

USER sml
WORKDIR ${DOMISML_HOME}
VOLUME ${DATA_DIR}
EXPOSE 8080

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
