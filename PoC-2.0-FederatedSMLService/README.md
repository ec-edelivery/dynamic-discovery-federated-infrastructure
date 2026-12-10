# Federated SML Service: DomiSML 5.1 with PostgreSQL and BIND9

## Introduction

This folder provides a Docker environment for one SML service of the federated
Dynamic Discovery Infrastructure. It has three services:

- **domisml**: the [DomiSML](https://ec.europa.eu/digital-building-blocks/sites/display/DIGITAL/DomiSML)
  service, version **5.1.0.4** (the latest 5.1 release), packaged as a Spring Boot
  application on a lightweight Alpine Linux image with a Java 21 runtime.
- **postgres**: a PostgreSQL 17 database for DomiSML.
- **bind9**: the `internetsystemsconsortium/bind9:9.18` DNS server. It is authoritative
  for the SML top domain (DNS zone) `SML_DNS_ZONE`, default `sml.tech.ecosystem.org`
  (see [SML top domain](#sml-top-domain-sml_dns_zone)). DomiSML writes the SMP and
  participant records to it with DNS dynamic updates (RFC 2136).

```
  SMP (SOAP client)                         DNS client (dig, DDC)
        |                                            |
        | http://localhost:18080/edelivery-sml       | localhost:55 (udp/tcp)
        v                                            v
  +-------------+   JDBC    +------------+     +-------------+
  |   domisml   |---------->|  postgres  |     |    bind9    |
  | 172.30.0.10 |           | 172.30.0.3 |     | 172.30.0.2  |
  +-------------+           +------------+     +-------------+
        |                                            ^
        +---- DNS UPDATE / AXFR (allowed by IP) ------+
```

The image is for **testing and demonstration only**. It does not use TSIG or SIG(0)
to sign the DNS updates, and SMP clients are authenticated with the
`Client-Cert`/`SSLClientCert` HTTP header. In a real deployment that header must only
be set by a reverse proxy that terminates the client TLS connection.

## Folder content

| Path | Description |
|---|---|
| `docker-compose.yml` | Starts postgres, bind9 and domisml on the network `fsml-net` (172.30.0.0/24). |
| `.env` | Environment for `docker-compose.yml`: the SML top domain `SML_DNS_ZONE`. |
| `docker-domisml/Dockerfile` | Builds the image `domisml:5.1.0.4`. |
| `docker-domisml/resources/entrypoint.sh` | Sets up the database on first start, writes the DomiSML configuration and starts DomiSML. |
| `docker-domisml/resources/template-data.sql` | Initial DomiSML data: configuration properties, the DNS subdomain and the trusted certificates. |
| `config/bind9/named.conf.template` | BIND9 configuration template, `@SML_DNS_ZONE@` is replaced at startup. Dynamic updates and zone transfers are allowed only from the domisml IP address. |
| `config/bind9/db.zone.template` | Initial zone file. It uses only names relative to the zone origin, so it works for any `SML_DNS_ZONE`. |

## Build the DomiSML image

The image is not published on any registry, so you build it locally. Run the commands
from the repository root:

    # with docker compose
    docker compose -f PoC-2.0-FederatedSMLService/docker-compose.yml build domisml

    # or with docker build
    docker build -t domisml:5.1.0.4 PoC-2.0-FederatedSMLService/docker-domisml/

The build has two stages:

1. **download** (`alpine`) downloads these files and checks their SHA-512 checksums:
   - the DomiSML Spring Boot jar `bdmsl-springboot-5.1.0.4-exec.jar` and the setup
     bundle `bdmsl-webapp-5.1.0.4-setup.zip` (database scripts, default keystore,
     truststore and encryption key), both from the
     [eDelivery artifact repository](https://ec.europa.eu/digital-building-blocks/artifact/#browse/browse:eDelivery:eu%2Feuropa%2Fec%2Fbdmsl)
   - the PostgreSQL JDBC driver `postgresql-42.7.15.jar` from Maven Central
2. **runtime** (`eclipse-temurin:21-jre-alpine`) adds `psql` (`postgresql-client`), which
   sets up the database, and `dig`/`nsupdate` (`bind-tools`) for troubleshooting.
   DomiSML runs as the non-root user `sml` (UID 1001).

You can change the versions with build arguments. When you change a version, give
the matching checksum too:

    docker build -t domisml:5.1.0.x \
      --build-arg DOMISML_VERSION=5.1.0.x \
      --build-arg DOMISML_SHA512=<sha512 of bdmsl-springboot-5.1.0.x-exec.jar> \
      --build-arg DOMISML_SETUP_SHA512=<sha512 of bdmsl-webapp-5.1.0.x-setup.zip> \
      PoC-2.0-FederatedSMLService/docker-domisml/

Build arguments: `DOMISML_VERSION`, `DOMISML_SHA512`, `DOMISML_SETUP_SHA512`,
`POSTGRESQL_JDBC_VERSION`, `POSTGRESQL_JDBC_SHA512`, `EDELIVERY_REPOSITORY`, `MAVEN_CENTRAL`.

### Why PostgreSQL needs extra setup

The DomiSML Spring Boot jar includes only the MySQL JDBC driver, and it falls back to
the MySQL Hibernate dialect when it finds no `sml.config.properties` on the
classpath. The entrypoint therefore:

- starts DomiSML with Spring Boot's `PropertiesLauncher` and
  `-Dloader.path=/opt/domisml/classes,/opt/domisml/lib`, which puts the PostgreSQL
  driver and the generated `sml.config.properties` on the classpath;
- writes the same database settings to `/opt/domisml/application.properties`, which
  DomiSML also reads, and to `/opt/domisml/classes/sml.config.properties`:

      sml.hibernate.dialect=org.hibernate.dialect.PostgreSQLDialect
      sml.jdbc.driver=org.postgresql.Driver
      sml.jdbc.url=jdbc:postgresql://<DB_HOST>:<DB_PORT>/<DB_NAME>
      sml.jdbc.user=<DB_USER>
      sml.jdbc.password=<DB_PASSWORD>

## Run the environment

From the repository root:

    # build (if needed) and start
    docker compose -f PoC-2.0-FederatedSMLService/docker-compose.yml up -d --build

    # follow the DomiSML startup (about 30 seconds) until "Started BdmslApplication"
    docker compose -f PoC-2.0-FederatedSMLService/docker-compose.yml logs -f domisml

    # stop and delete all data (database, DNS zone, DomiSML configuration)
    docker compose -f PoC-2.0-FederatedSMLService/docker-compose.yml down -v

Exposed ports on the host:

| Service | Host port | Use |
|---|---|---|
| domisml | `18080` | DomiSML web UI and SOAP services: http://localhost:18080/edelivery-sml/ |
| bind9 | `55` (udp/tcp) | DNS queries: `dig @localhost -p 55 ...` |
| postgres | `127.0.0.1:15432` | Database access, for example with `psql -h localhost -p 15432 -U sml domisml` |

The ports are different from the main PoC environment (resolver on port 54) and the
UC04 SML services (ports 10088, 10195 and 19914), and the network uses the subnet
172.30.0.0/24. So both environments can run at the same time.

## Configuration

### SML top domain (SML_DNS_ZONE)

The top domain of the SML service is the DNS zone that BIND9 serves and DomiSML
updates. It is set once, with the variable `SML_DNS_ZONE` in the file `.env`. Docker
Compose reads `.env` from the folder of the compose file, also when you start it from
the repository root with `-f`.

| `SML_DNS_ZONE` | Participant domain | Use |
|---|---|---|
| `sml.tech.ecosystem.org` (default) | `sml.tech.ecosystem.org` | Local PoC. |
| `fsml-poc.test.tech.peppol.org` | `fsml-poc.test.tech.peppol.org` | Example: OpenPeppol federated SML test zone. |

DomiSML registers the participants directly in the top domain, for example
`<hash>.iso6523-actorid-upis.sml.tech.ecosystem.org`. Lookups that contain the ICD
code are redirected there with DNAME records, see
[Route ICD codes with DNAME records](#route-icd-codes-with-dname-records).

`docker-compose.yml` passes the value to:

- **bind9**: at every start, the command replaces `@SML_DNS_ZONE@` in
  `config/bind9/named.conf.template` and writes `/etc/bind/named.conf`. At the first
  start for a zone, it copies `config/bind9/db.zone.template` to
  `/var/cache/bind/db.<SML_DNS_ZONE>`.
- **domisml**: `DNS_ZONE=<SML_DNS_ZONE>` and `DNS_DOMAIN=<SML_DNS_ZONE>`.

To use another top domain, edit `.env`:

    # .env
    SML_DNS_ZONE=fsml-poc.test.tech.peppol.org

or override it in the shell, which takes precedence over `.env`:

    SML_DNS_ZONE=fsml-poc.test.tech.peppol.org \
      docker compose -f PoC-2.0-FederatedSMLService/docker-compose.yml up -d

Check the values that Compose uses with
`docker compose -f PoC-2.0-FederatedSMLService/docker-compose.yml config`.

DomiSML stores the zone in its database (`bdmsl_subdomain`) at the first start only.
**After you change `SML_DNS_ZONE`, reset the environment with `down -v`**, or DomiSML
keeps sending updates for the old zone, which BIND9 no longer serves.

In this PoC BIND9 is only reachable on host port 55. For a public domain such as
`fsml-poc.test.tech.peppol.org` to resolve on the Internet, the parent zone must also
delegate it (NS and glue records) to a public address of this BIND9 server.

### DomiSML container

The entrypoint reads these environment variables:

| Variable | Default | Description |
|---|---|---|
| `DB_HOST` | `postgres` | PostgreSQL host name. |
| `DB_PORT` | `5432` | PostgreSQL port. |
| `DB_NAME` | `domisml` | Database name. |
| `DB_USER` | `sml` | Database user. It needs the rights to create tables when the database is set up. |
| `DB_PASSWORD` | `changeme` | Database user password. |
| `DB_WAIT_TIMEOUT` | `120` | How many seconds to wait for the database at startup. |
| `DNS_ENABLED` | `false` | `true` to register the records in the DNS server (`dnsClient.enabled`). |
| `DNS_SERVER` | `bind9` | Host name or IP address of the DNS server (`dnsClient.server`). |
| `DNS_ZONE` | `sml.tech.ecosystem.org` | DNS zone that holds `DNS_DOMAIN`. It must match a zone in the BIND9 configuration. `docker-compose.yml` sets it from `SML_DNS_ZONE`. |
| `DNS_DOMAIN` | `<DNS_ZONE>` | DomiSML subdomain: the DNS domain where the participant records are registered. `docker-compose.yml` sets it to `<SML_DNS_ZONE>`. |
| `PARTICIPANT_ID_REGEXP` | `^.*$` | Regular expression that the participant identifiers of this subdomain must match. |
| `SMP_ISSUER_CERTIFICATE` | `CN=Test intermediate Issuer 01,OU=eDelivery,O=DIGIT,C=BE` | Subject of the issuer certificate that is trusted for SMP certificates. |
| `ADMIN_CERTIFICATE` | `CN=AdministratorSML,OU=B4,O=DIGIT,C=BE` | Subject of the administrator certificate. |
| `JAVA_OPTS` | (empty) | Extra JVM options, for example `-Xmx1g`. |

In `docker-compose.yml`, a `$` in a value must be written as `$$`, for example
`PARTICIPANT_ID_REGEXP: ^.*$$`.

The `DNS_*`, `PARTICIPANT_ID_REGEXP` and certificate variables are used **only when
the database is set up for the first time**. After that, DomiSML reads the values from the database tables `bdmsl_configuration` and
`bdmsl_subdomain`. To apply new values, either reset the environment with
`down -v`, or change the tables directly:

    docker exec -it fsml-postgres psql -U sml domisml \
      -c "update bdmsl_configuration set value='bind9', last_updated_on=now() where property='dnsClient.server'"

DomiSML reloads the configuration properties every minute
(`sml.property.refresh.cronJobExpression`).

Optional mount points of the DomiSML container:

| Mount point | Description |
|---|---|
| `/data` | Volume with the security files (`/data/config`). |
| `/opt/domisml/init-configuration` | Files copied to `/data/config` at every start, for example your own `keystore.jks`, `truststore.p12` or `encriptionPrivateKey.private`. They replace the default files from the DomiSML setup bundle. |
| `/opt/domisml/init-scripts` | `*.sql` files run in alphabetical order after the database is set up for the first time, for example to add more subdomains or trusted certificates. |

### PostgreSQL

The `postgres` service uses the official `postgres:17-alpine` image. It creates the
database and user from `POSTGRES_DB`, `POSTGRES_USER` and `POSTGRES_PASSWORD`. These
values must match `DB_NAME`, `DB_USER` and `DB_PASSWORD` of the domisml service.

The DomiSML tables are **not** created by PostgreSQL. On the first start, the domisml
entrypoint checks whether the table `bdmsl_configuration` exists. If it does not, it
runs, in one transaction:

1. `database-scripts/postgresql.ddl` from the DomiSML 5.1.0.4 setup bundle (tables and sequences)
2. `template-data.sql`, with the environment variables passed as `psql` variables
3. the optional custom scripts from `/opt/domisml/init-scripts`

To use an external PostgreSQL server, remove the `postgres` service and point
`DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER` and `DB_PASSWORD` to it. The user needs
the rights to create tables and sequences in the database.

### BIND9

The `bind9` service mounts `config/bind9` read-only at `/etc/bind-init`. At every start
it generates `/etc/bind/named.conf` from `named.conf.template` for the zone
`SML_DNS_ZONE`. At the first start for a zone it copies `db.zone.template` to
`db.<SML_DNS_ZONE>` in the volume `bind9-data` (`/var/cache/bind`). BIND9 then keeps
the zone and its journal of dynamic updates there. The committed zone file is therefore never changed by the tests. Run `down -v`
to go back to the initial zone. `named` runs in the foreground (`-g`) and logs to the
container output: `docker logs fsml-bind9`.

For DomiSML to manage a zone, `config/bind9/named.conf.template` must allow it to:

- **send dynamic updates** (`allow-update`), to add and remove the NAPTR, CNAME and
  DNAME records;
- **transfer the zone** (`allow-transfer`), for the DomiSML `listDNS` page.

In this PoC both are allowed by the fixed IP address of the domisml container
(`acl "domisml" { 172.30.0.10; }`). If you change the IP address in
`docker-compose.yml`, change the ACL too.

To add another zone:

1. Add a `zone` block to `named.conf.template` with the same `allow-update` and
   `allow-transfer` settings, and add its zone file to `config/bind9/`.
2. Copy the zone file into `/var/cache/bind` in the `bind9` command of
   `docker-compose.yml`, the same way as `db.zone.template`.
3. Register the new subdomain in DomiSML: in `bdmsl_subdomain`, set `dns_zone` to the
   new zone, using an init script or the DomiSML admin services.

## Test

The test commands use the shell variable `SML_DNS_ZONE`. Set it to the value in `.env`:

    SML_DNS_ZONE=sml.tech.ecosystem.org
    # or, for the example zone
    SML_DNS_ZONE=fsml-poc.test.tech.peppol.org

The expected responses show the default zone `sml.tech.ecosystem.org`.

### Smoke test

    # DNS server answers
    dig @localhost -p 55 test.${SML_DNS_ZONE}
    # expected: test.sml.tech.ecosystem.org. 60 IN A 127.0.0.1

    # DomiSML is up
    curl -s -o /dev/null -w '%{http_code}\n' http://localhost:18080/edelivery-sml/
    # expected: 200

If `dig` is not installed on the host, use it from the domisml container:
`docker exec fsml-domisml dig @bind9 test.${SML_DNS_ZONE}`.

### Register an SMP and a participant

The SOAP requests authenticate the SMP with the `Client-Cert` header. Its issuer
must match `SMP_ISSUER_CERTIFICATE`, and its subject must match
`authorization.smp.certSubjectRegex` (`CN=SMP_...`):

    CLIENT_CERT='sno=0004&subject=EMAILADDRESS=test.smp@te11st.be, CN=SMP_TEST,OU=B4,O=DIGIT,C=BE&validfrom=Jun 1 10:37:53 2024 CEST&validto=Jun 1 10:37:53 2035 CEST&issuer=EMAILADDRESS=root@test.be,CN=Test intermediate Issuer 01,OU=eDelivery,O=DIGIT,C=BE'

    # 1. register the SMP exampleSMP01
    curl -s -H 'Content-Type: text/xml' -H "Client-Cert: ${CLIENT_CERT}" \
      http://localhost:18080/edelivery-sml/manageservicemetadata --data-binary @- <<'EOF'
    <soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ns="http://busdox.org/serviceMetadata/locator/1.0/">
      <soapenv:Header/>
      <soapenv:Body>
        <ns:CreateServiceMetadataPublisherService>
          <ns:PublisherEndpoint>
            <ns:LogicalAddress>http://localhost/smp</ns:LogicalAddress>
            <ns:PhysicalAddress>0.0.0.0</ns:PhysicalAddress>
          </ns:PublisherEndpoint>
          <ns:ServiceMetadataPublisherID>exampleSMP01</ns:ServiceMetadataPublisherID>
        </ns:CreateServiceMetadataPublisherService>
      </soapenv:Body>
    </soapenv:Envelope>
    EOF

    # 2. register the participant iso6523-actorid-upis::0088:test01 on the SMP
    curl -s -H 'Content-Type: text/xml' -H "Client-Cert: ${CLIENT_CERT}" \
      http://localhost:18080/edelivery-sml/manageparticipantidentifier --data-binary @- <<'EOF'
    <soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ns="http://busdox.org/serviceMetadata/locator/1.0/" xmlns:ns1="http://busdox.org/transport/identifiers/1.0/">
      <soapenv:Header/>
      <soapenv:Body>
        <ns:CreateParticipantIdentifier>
          <ns:ServiceMetadataPublisherID>exampleSMP01</ns:ServiceMetadataPublisherID>
          <ns1:ParticipantIdentifier scheme="iso6523-actorid-upis">0088:test01</ns1:ParticipantIdentifier>
        </ns:CreateParticipantIdentifier>
      </soapenv:Body>
    </soapenv:Envelope>
    EOF

A successful call returns an empty SOAP body (`<soap:Body/>`).

The participant record is now in the BIND9 zone. The hash is
`base32(sha256("0088:test01"))`:

    dig @localhost -p 55 LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.iso6523-actorid-upis.${SML_DNS_ZONE} NAPTR

    ;; ANSWER SECTION:
    LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN NAPTR 100 10 "U" "Meta:SMP" "!.*!http://localhost/smp!" .

The records DomiSML manages are also listed at http://localhost:18080/edelivery-sml/listDNS.
The SoapUI project `uc04-registration/domisml-soapui-project-examples.xml` has more
request examples. Change the endpoint port to `18080` to use them here.

### Route ICD codes with DNAME records

DomiSML registers a participant under the scheme only:
`<hash>.iso6523-actorid-upis.<SML_DNS_ZONE>`. The ICD code is already part of the
hashed identifier (`0088:test01`). A DNS client that also puts the ICD code in the
query name, for example `<hash>.0195.iso6523-actorid-upis.<SML_DNS_ZONE>`, needs a
**DNAME** record per ICD code. A DNAME record redirects every name *below* its owner
name to the same name below the target (RFC 6672). For the ICD codes 0195, 0184, 0888
and 0130:

    0195.iso6523-actorid-upis.sml.tech.ecosystem.org IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org
    0184.iso6523-actorid-upis.sml.tech.ecosystem.org IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org
    0888.iso6523-actorid-upis.sml.tech.ecosystem.org IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org
    0130.iso6523-actorid-upis.sml.tech.ecosystem.org IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org

A lookup is then resolved in two steps:

    <hash>.0195.iso6523-actorid-upis.sml.tech.ecosystem.org
      -> DNAME -> <hash>.iso6523-actorid-upis.sml.tech.ecosystem.org  (NAPTR registered by DomiSML)

The target does not have to be in the same zone. In a federated setup, a DNAME record
can send the lookups for one ICD code to the zone of the SML service that is
responsible for it, for example
`0195.iso6523-actorid-upis.sml.tech.ecosystem.org IN DNAME iso6523-actorid-upis.<other SML zone>`.

#### Add the records with the SML admin service

The DomiSML admin SOAP service `bdmsladminservice` adds and deletes DNS records of any
type in the zones that DomiSML manages, with the operations `AddDNSRecord` and
`DeleteDNSRecord`. DomiSML sends the records to BIND9 with DNS dynamic updates, the
same way as the participant records.

- Endpoint: http://localhost:18080/edelivery-sml/bdmsladminservice
  (WSDL: http://localhost:18080/edelivery-sml/bdmsladminservice?wsdl)
- Request namespace: `ec:services:wsdl:BDMSL:admin:data:1.0`
- Authentication: the `Client-Cert` header with the administrator certificate. Its
  subject and issuer must match `ADMIN_CERTIFICATE` (default
  `CN=AdministratorSML,OU=B4,O=DIGIT,C=BE`). The SMP certificate is rejected with
  `[ERR-102] Certificate ... does not match or was not found`.

Request fields:

| Field | Value |
|---|---|
| `Type` | `DNAME` |
| `Name` | Owner name of the record, fully qualified, inside `DNSZone`: `<ICD>.iso6523-actorid-upis.<SML_DNS_ZONE>` |
| `DNSZone` | Zone that BIND9 serves and DomiSML updates: `<SML_DNS_ZONE>` |
| `Value` | Target domain: `iso6523-actorid-upis.<SML_DNS_ZONE>` |

Add the four DNAME records (set `SML_DNS_ZONE` first, see [Test](#test)):

    ADMIN_CERT='sno=0005&subject=CN=AdministratorSML,OU=B4,O=DIGIT,C=BE&validfrom=Jun 1 10:37:53 2024 CEST&validto=Jun 1 10:37:53 2035 CEST&issuer=CN=AdministratorSML,OU=B4,O=DIGIT,C=BE'

    for ICD in 0195 0184 0888 0130; do
    curl -s -H 'Content-Type: text/xml' -H "Client-Cert: ${ADMIN_CERT}" \
      http://localhost:18080/edelivery-sml/bdmsladminservice --data-binary @- <<EOF
    <soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:adm="ec:services:wsdl:BDMSL:admin:data:1.0">
      <soapenv:Header/>
      <soapenv:Body>
        <adm:AddDNSRecordRequest>
          <adm:Type>DNAME</adm:Type>
          <adm:Name>${ICD}.iso6523-actorid-upis.${SML_DNS_ZONE}</adm:Name>
          <adm:DNSZone>${SML_DNS_ZONE}</adm:DNSZone>
          <adm:Value>iso6523-actorid-upis.${SML_DNS_ZONE}</adm:Value>
        </adm:AddDNSRecordRequest>
      </soapenv:Body>
    </soapenv:Envelope>
    EOF
    echo
    done

The heredoc delimiter `EOF` is not quoted here, so the shell fills in `${ICD}` and
`${SML_DNS_ZONE}`. Each call returns the added record:

    <AddDNSRecordResponse xmlns="ec:services:wsdl:BDMSL:admin:data:1.0"><Type>DNAME</Type><Name>0195.iso6523-actorid-upis.sml.tech.ecosystem.org</Name><DNSZone>sml.tech.ecosystem.org</DNSZone><Value>iso6523-actorid-upis.sml.tech.ecosystem.org</Value></AddDNSRecordResponse>

Check the records:

    docker exec fsml-domisml dig @bind9 ${SML_DNS_ZONE} AXFR | grep DNAME

    0130.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org.
    0184.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org.
    0195.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org.
    0888.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org.

The records are also listed at http://localhost:18080/edelivery-sml/listDNS.

Look up the participant registered in
[Register an SMP and a participant](#register-an-smp-and-a-participant) with the ICD
code in the name. BIND9 returns the DNAME record, the CNAME record it derives from it,
and the NAPTR record of the target:

    dig @localhost -p 55 LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.0195.iso6523-actorid-upis.${SML_DNS_ZONE} NAPTR

    ;; ANSWER SECTION:
    0195.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN DNAME iso6523-actorid-upis.sml.tech.ecosystem.org.
    LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.0195.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN CNAME LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.iso6523-actorid-upis.sml.tech.ecosystem.org.
    LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN NAPTR 100 10 "U" "Meta:SMP" "!.*!http://localhost/smp!" .

#### Delete a record

`DeleteDNSRecord` deletes all records with the given name, and returns them:

    curl -s -H 'Content-Type: text/xml' -H "Client-Cert: ${ADMIN_CERT}" \
      http://localhost:18080/edelivery-sml/bdmsladminservice --data-binary @- <<EOF
    <soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:adm="ec:services:wsdl:BDMSL:admin:data:1.0">
      <soapenv:Header/>
      <soapenv:Body>
        <adm:DeleteDNSRecordRequest>
          <adm:Name>0130.iso6523-actorid-upis.${SML_DNS_ZONE}</adm:Name>
          <adm:DNSZone>${SML_DNS_ZONE}</adm:DNSZone>
        </adm:DeleteDNSRecordRequest>
      </soapenv:Body>
    </soapenv:Envelope>
    EOF

    # expected: status NXDOMAIN
    dig @localhost -p 55 0130.iso6523-actorid-upis.${SML_DNS_ZONE} DNAME

#### Rules for DNAME records

- A DNAME record redirects only the names *below* its owner name, not the owner
  name itself. The owner name can still have other records, except CNAME.
- DomiSML must not register records below a DNAME owner name: BIND9 accepts them,
  but never returns them. With the default configuration this cannot happen, because
  DomiSML writes participants to `<hash>.iso6523-actorid-upis.<SML_DNS_ZONE>`, without
  the ICD code. It can happen with an identifier template, see
  [Put the ICD code in the participant DNS name](#put-the-icd-code-in-the-participant-dns-name).
- DomiSML stores the records that it adds with the admin service in the table
  `bdmsl_dns_record`, and BIND9 keeps them in the zone. `down -v` deletes both: add
  the records again after a reset.

### Put the ICD code in the participant DNS name

The previous chapter keeps the flat zone: all participant records are directly under
`iso6523-actorid-upis.<SML_DNS_ZONE>`, without the ICD code, and DNAME records map the
ICD-qualified names onto them. To migrate to a zone partitioned by ICD code, DomiSML
writes the ICD code into the DNS name of every new participant record:

| Identifier | Default DNS name | DNS name with the identifier template |
|---|---|---|
| `iso6523-actorid-upis::0088:test01` | `<hash>.iso6523-actorid-upis.<SML_DNS_ZONE>` | `<hash>.0088.iso6523-actorid-upis.<SML_DNS_ZONE>` |

In both cases `<hash>` is `base32(sha256("0088:test01"))`. Only the DNS suffix changes.

This is set with the DomiSML property `partyIdentifier.template`, the *Template Party
Identifier* of the
[DomiSML 5.1 documentation](https://docs.edelivery.tech.ec.europa.eu/domisml/5.1/#_template_party_identifier).
DomiSML checks the template first, before its built-in identifier formats. The
template applies to all subdomains, and only to identifiers whose scheme matches
`MATCH_SCHEME_REGEXP`. Other identifiers keep the default DNS name.

#### Template parameters

| Parameter | Value in this example | Description |
|---|---|---|
| `MATCH_SCHEME_REGEXP` | `^(?i)(iso6523-actorid-upis)` | The template is used only for identifiers whose scheme matches. |
| `ID_TMPL` | `${scheme}::${identifier}` | Format of the normalized identifier. |
| `ID_SPLIT_REGEXP` | `^(?i)\s*(::)?(?<scheme>(iso6523-actorid-upis))::?(?<identifier>.+)?\s*$` | Splits the identifier into the named groups `scheme` and `identifier`. They are used for the formatting and for the hash. |
| `DNS_SUFFIX_TMPL` | `${icd}.${scheme}` | Format of the DNS suffix after the hash: `0088.iso6523-actorid-upis`. |
| `DNS_SUFFIX_SPLIT_REGEXP` | `^(?i)\s*(::)?(?<scheme>(iso6523-actorid-upis))::?(?<icd>[0-9]{4})?:(?<identifier>.+)?\s*$` | Splits the identifier into the named groups used in `DNS_SUFFIX_TMPL`: `scheme` and `icd` (the 4 digits before the first `:` of the identifier value). |
| `DNS_HASH_MODE` | `IDENTIFIER_IN_HASH` | What is hashed. `IDENTIFIER_IN_HASH`: the identifier value only (`0088:test01`). `ALL_IN_HASH`: the complete identifier. `SCHEMA_AFTER_HASH`: the identifier value, with the scheme added after the hash. |

#### Format of the property value

DomiSML 5.1.0.4 parses the property value as follows:

- Entries are separated by `;`. Spaces and line breaks around keys and values are
  removed.
- The **first `:`** of an entry separates the key from the value. Later `:` characters
  belong to the value.
- `\` escapes the next character and is removed. A regular expression `\s` must
  therefore be written `\\s`, and a `;` in a value must be written `\;`.

> **Note:** the property reference of the DomiSML 5.1 documentation shows the entries
> as `KEY=value` with single backslashes (`\s`). DomiSML 5.1.0.4 does not read that
> format: the template is then silently not used, and the participants keep the
> default DNS name. Use `KEY:value` and `\\s`, as in the examples below.

The property value of this example:

    MATCH_SCHEME_REGEXP:^(?i)(iso6523-actorid-upis);
    ID_TMPL:${scheme}::${identifier};
    ID_SPLIT_REGEXP:^(?i)\\s*(::)?(?<scheme>(iso6523-actorid-upis))::?(?<identifier>.+)?\\s*$;
    DNS_SUFFIX_TMPL:${icd}.${scheme};
    DNS_SUFFIX_SPLIT_REGEXP:^(?i)\\s*(::)?(?<scheme>(iso6523-actorid-upis))::?(?<icd>[0-9]{4})?:(?<identifier>.+)?\\s*$;
    DNS_HASH_MODE:IDENTIFIER_IN_HASH

#### Set the template with the SML admin service

The admin operation `SetProperty` changes the property in the running DomiSML. The
request uses the same endpoint and administrator certificate as in
[Add the records with the SML admin service](#add-the-records-with-the-sml-admin-service).
The value is wrapped in `CDATA`, because the regular expressions contain `<` and `>`,
and the heredoc delimiter is quoted (`'EOF'`), so the shell does not change `$` or `\`:

    curl -s -H 'Content-Type: text/xml' -H "Client-Cert: ${ADMIN_CERT}" \
      http://localhost:18080/edelivery-sml/bdmsladminservice --data-binary @- <<'EOF'
    <soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:adm="ec:services:wsdl:BDMSL:admin:data:1.0">
      <soapenv:Header/>
      <soapenv:Body>
        <adm:SetPropertyRequest>
          <adm:Key>partyIdentifier.template</adm:Key>
          <adm:Value><![CDATA[
            MATCH_SCHEME_REGEXP:^(?i)(iso6523-actorid-upis);
            ID_TMPL:${scheme}::${identifier};
            ID_SPLIT_REGEXP:^(?i)\\s*(::)?(?<scheme>(iso6523-actorid-upis))::?(?<identifier>.+)?\\s*$;
            DNS_SUFFIX_TMPL:${icd}.${scheme};
            DNS_SUFFIX_SPLIT_REGEXP:^(?i)\\s*(::)?(?<scheme>(iso6523-actorid-upis))::?(?<icd>[0-9]{4})?:(?<identifier>.+)?\\s*$;
            DNS_HASH_MODE:IDENTIFIER_IN_HASH
          ]]></adm:Value>
        </adm:SetPropertyRequest>
      </soapenv:Body>
    </soapenv:Envelope>
    EOF

The response returns the stored property. DomiSML applies it at the next property
refresh, within one minute (`sml.property.refresh.cronJobExpression`). Check the stored
value with:

    docker exec fsml-postgres psql -U sml domisml -tAc \
      "select value from bdmsl_configuration where property='partyIdentifier.template'"

To switch the template off again, call `SetProperty` with an empty `Value`.

#### Test

Register the SMP and the participant `iso6523-actorid-upis::0088:test01` as in
[Register an SMP and a participant](#register-an-smp-and-a-participant). The record
now has the ICD code in its name:

    dig @localhost -p 55 LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.0088.iso6523-actorid-upis.${SML_DNS_ZONE} NAPTR

    ;; ANSWER SECTION:
    LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.0088.iso6523-actorid-upis.sml.tech.ecosystem.org. 60 IN NAPTR 100 10 "U" "Meta:SMP" "!.*!http://localhost/smp!" .

The name without the ICD code,
`LMHBM64R2VOF2IJIOGG2FXVWGYE42GF3CT7UF6EMOEWDS7ID3I2A.iso6523-actorid-upis.${SML_DNS_ZONE}`,
has no record.

#### Rules for the identifier template

- **Use either the template or a DNAME record for an ICD code, not both.** With the
  template, DomiSML writes `<hash>.0195.iso6523-actorid-upis.<SML_DNS_ZONE>`. If the
  DNAME record `0195.iso6523-actorid-upis.<SML_DNS_ZONE>` from the previous chapter
  exists, BIND9 accepts the update, but the DNAME record hides the new record: the
  lookup is redirected to `<hash>.iso6523-actorid-upis.<SML_DNS_ZONE>` and returns
  `NXDOMAIN`. Delete those DNAME records with `DeleteDNSRecord` before you switch on
  the template.
- The template is used only for participants registered after it was applied.
  Existing participant records keep their DNS name.
- The template changes only the DNS name. The identifier stored in DomiSML and the
  hash stay the same.

## Useful commands

    # DomiSML, BIND9 and PostgreSQL logs
    docker logs -f fsml-domisml
    docker logs -f fsml-bind9

    # database console
    docker exec -it fsml-postgres psql -U sml domisml

    # full zone content as DomiSML sees it (zone transfer)
    docker exec fsml-domisml dig @bind9 ${SML_DNS_ZONE} AXFR

    # manual dynamic update from the domisml container (allowed by the bind9 ACL)
    docker exec -it fsml-domisml sh -c "printf 'server bind9\nzone ${SML_DNS_ZONE}.\nupdate add manual.${SML_DNS_ZONE}. 60 A 127.0.0.1\nsend\n' | nsupdate"
