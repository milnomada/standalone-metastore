# Standalone Metastore

Build an Hive Metastore docker image using custom Hive Metastore versions.

The motivation behind this project is to add the ability of using wider range of versions when building the Hive Metastore image.  
As provided by the [milnomada/hive-metastore](https://github.com/milnomada/hive-metastore) project, due to limited source package versions, the hive metastore can be build using the only `3.3.0` or `4.2.0` versions present on the [Hive downloads repository](https://downloads.apache.org/hive/).

The base source for this project has been obtained from [this](https://github.com/apache/hive/tree/master/standalone-metastore/packaging/src/docker) Apache Hive Github repository.

## Changes

- Replaced broken references to repository https://downloads.apache.org/hive/hive-standalone-metastore-$HIVE_VERSION/hive-standalone-metastore-$HIVE_VERSION-bin.tar.gz
- Add external databse configuration
- Extended core-site.xml.template and metastore-site.xml.template with more configurable properties
- Thrift server support
- Postgres support
- Apply [HIVE-28487](https://issues.apache.org/jira/browse/HIVE-28487) patch
- Replace `eclipse-temurin:21` by `openjdk:22` as base image
- Use AWS sdk v2 in [bundle:2.43.0](https://mvnrepository.com/artifact/software.amazon.awssdk/bundle/2.43.0)
