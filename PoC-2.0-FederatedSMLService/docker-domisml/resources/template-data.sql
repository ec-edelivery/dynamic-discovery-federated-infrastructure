-- DomiSML initial data for PostgreSQL.
-- The script is executed by psql: the :'variable' placeholders are set by
-- entrypoint.sh from the container environment variables and are quoted by psql.

insert into bdmsl_configuration(property, value, description, created_on, last_updated_on) values
('authentication.bluecoat.enabled','true','Enable/Disable Client-Cert header authentication. Possible values: true/false.', NOW(), NOW()),
('authentication.sslclientcert.enabled','true','Enable/Disable SSLClientCert header authentication. Possible values: true/false', NOW(), NOW()),
('useProxy','false','true if a proxy is required to connect to the internet. Possible values: true/false', NOW(), NOW()),
('signResponse','false','true if the responses must be signed. Possible values: true/false', NOW(), NOW()),
('keystorePassword','vXA7JjCy0iDQmX1UEN1Qwg==','Base64 encrypted password for Keystore.', NOW(), NOW()),
('keystoreFileName','keystore.jks','The keystore file. Should be just the filename if the file is in the classpath or in the configurationDir', NOW(), NOW()),
('keystoreType','JKS','The keystore type. Possible values: JKS/PKCS12.', NOW(), NOW()),
('keystoreAlias','sendercn','The alias in the keystore.', NOW(), NOW()),
('truststorePassword','CmBwV155qIcuOR4QPh+a2w==','Base64 encrypted password for Truststore.', NOW(), NOW()),
('truststoreFileName','truststore.p12','The truststore file. Should be just the filename if the file is in the classpath or in the configurationDir', NOW(), NOW()),
('truststoreType','PKCS12','The truststore type. Possible values: JKS/PKCS12.', NOW(), NOW()),
('encriptionPrivateKey','encriptionPrivateKey.private','Name of the 256 bit AES secret key to encrypt or decrypt passwords.', NOW(), NOW()),
('dnsClient.server',:'dns_server','The DNS server', NOW(), NOW()),
('dnsClient.enabled',:'dns_enabled','true if registration of DNS records is required. Must be true in production. Possible values: true/false', NOW(), NOW()),
('dnsClient.publisherPrefix','publisher','The prefix for the publisher (SMP) DNS records.', NOW(), NOW()),
('dnsClient.show.entries','true','if true than service ListDNS transfer and show the DNS entries. (Not recommended for large zones). Possible values: true/false', NOW(), NOW()),
('dnsClient.SIG0Enabled','false','true if the SIG0 signing is enabled. Possible values: true/false', NOW(), NOW()),
('dnsClient.SIG0PublicKeyName','','The public key name of the SIG0 key', NOW(), NOW()),
('dnsClient.SIG0KeyFileName','','The actual SIG0 key file. Should be just the filename if the file is in the classpath or in the configurationDir', NOW(), NOW()),
('dataInconsistencyAnalyzer.cronJobExpression','0 0 3 ? * *','Cron expression for dataInconsistencyChecker job. Example: 0 0 3 ? * * (everyday at 3:00 am)', NOW(), NOW()),
('configurationDir',:'configuration_dir','The absolute path to the folder containing all the configuration files (keystore and sig0 key)', NOW(), NOW()),
('authorization.smp.certSubjectRegex','^.*(CN=SMP_|OU=PEPPOL TEST SMP).*$','User with ROOT-CA is granted SMP_ROLE only if its certificates Subject matches configured regexp', NOW(), NOW()),
('sml.property.refresh.cronJobExpression','5 */1 * * * *','Properties update', NOW(), NOW()),
('sml.cluster.enabled','false','Define if application is set in cluster.', NOW(), NOW()),
('partyIdentifier.template',:'identifier_dns_template','Experimental participant DNS formatting', NOW(), NOW());

insert into bdmsl_subdomain(subdomain_id, subdomain_name, dns_zone, description, participant_id_regexp, dns_record_types, smp_url_schemas, created_on, last_updated_on) values
(1, :'dns_domain', :'dns_zone', 'Domain for ' || :'dns_domain', :'participant_id_regexp', 'naptr', 'all', NOW(), NOW());
select setval('bdmsl_subdomain_seq', (select max(subdomain_id) from bdmsl_subdomain));

insert into bdmsl_certificate_domain(id, certificate, crl_url, is_root_ca, fk_subdomain_id, created_on, last_updated_on, is_admin) values
(nextval('bdmsl_certificate_domain_seq'), :'smp_issuer_certificate', '', true, 1, NOW(), NOW(), false),
(nextval('bdmsl_certificate_domain_seq'), :'admin_certificate', '', false, 1, NOW(), NOW(), true);
