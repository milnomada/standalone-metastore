#
# Licensed to the Apache Software Foundation (ASF) under one or more
# contributor license agreements.  See the NOTICE file distributed with
# this work for additional information regarding copyright ownership.
# The ASF licenses this file to You under the Apache License, Version 2.0
# (the "License"); you may not use this file except in compliance with
# the License.  You may obtain a copy of the License at
#
#    http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#
ARG BUILD_ENV=local

FROM ubuntu AS local
ONBUILD COPY hadoop-*.tar.gz /opt
ONBUILD COPY hive-standalone-metastore-*-bin.tar.gz /opt

FROM ubuntu AS char
ARG HADOOP_VERSION
ARG HIVE_VERSION
ONBUILD RUN apt-get update && apt-get -y install wget
ONBUILD COPY hadoop-$HADOOP_VERSION.tar.gz /opt
ONBUILD RUN wget --no-verbose https://repo1.maven.org/maven2/org/apache/hive/hive-standalone-metastore-server/$HIVE_VERSION/hive-standalone-metastore-server-$HIVE_VERSION-bin.tar.gz -O hive-standalone-metastore-$HIVE_VERSION-bin.tar.gz
ONBUILD RUN mv hive-standalone-metastore-$HIVE_VERSION-bin.tar.gz /opt

FROM ubuntu AS release
ARG HADOOP_VERSION
ARG HIVE_VERSION
ONBUILD RUN apt-get update && apt-get -y install wget
ONBUILD RUN wget --no-verbose https://archive.apache.org/dist/hadoop/core/hadoop-$HADOOP_VERSION/hadoop-$HADOOP_VERSION.tar.gz && \
  wget --no-verbose https://repo1.maven.org/maven2/org/apache/hive/hive-standalone-metastore-server/$HIVE_VERSION/hive-standalone-metastore-server-$HIVE_VERSION-bin.tar.gz
ONBUILD RUN mv hadoop-$HADOOP_VERSION.tar.gz /opt && \
  mv hive-standalone-metastore-$HIVE_VERSION-bin.tar.gz /opt

FROM ubuntu AS hybrid
ARG HADOOP_VERSION
ARG HIVE_VERSION
ONBUILD RUN apt-get update && apt-get -y install wget
ONBUILD RUN wget --no-verbose https://archive.apache.org/dist/hadoop/core/hadoop-$HADOOP_VERSION/hadoop-$HADOOP_VERSION.tar.gz
ONBUILD COPY ./hive-standalone-metastore-$HIVE_VERSION-bin.tar.gz /opt
ONBUILD RUN mv hadoop-$HADOOP_VERSION.tar.gz /opt

FROM ${BUILD_ENV} AS env
RUN echo ${BUILD_ENV}
ARG HADOOP_VERSION
ARG HIVE_VERSION

RUN apt-get update && \
    apt-get install -y wget curl

RUN tar -xzv \
      --exclude="hadoop-$HADOOP_VERSION/lib/native" \
      --exclude="hadoop-$HADOOP_VERSION/share/doc" \
      --exclude="hadoop-$HADOOP_VERSION/share/hadoop/client" \
      --exclude="hadoop-$HADOOP_VERSION/share/hadoop/tools" \
      --exclude="hadoop-$HADOOP_VERSION/share/hadoop/yarn/*" \
      --exclude="*/jdiff" \
      --exclude="*/sources" \
      --exclude="*tests.jar" \
      --exclude="*/webapps" \
      -f /opt/hadoop-$HADOOP_VERSION.tar.gz \
      -C /opt/ && \
    \
    find /opt/hadoop-$HADOOP_VERSION/share/hadoop/common/lib \
      \( -name "jetty-*.jar" -o -name "zookeeper-*.jar" -o -name "netty-*.jar" \) \
      -delete && \
    # Extract hadoop jars only
    tar -xzv  \
      -f /opt/hadoop-$HADOOP_VERSION.tar.gz \
      -C /opt/ \
      --wildcards "hadoop-$HADOOP_VERSION/share/hadoop/tools/lib/hadoop-*.jar" && \
    # INSTALL HIVE
    tar -xzv  \
      -f /opt/hive-standalone-metastore-$HIVE_VERSION-bin.tar.gz \
      -C /opt/

RUN \
  echo "Download and install the database connector" && \
  curl -L https://jdbc.postgresql.org/download/postgresql-$POSTGRES_CONNECTOR_VERSION.jar --output /opt/postgresql-$POSTGRES_CONNECTOR_VERSION.jar && \
  ln -s /opt/postgresql-$POSTGRES_CONNECTOR_VERSION.jar /opt/hadoop-$HADOOP_VERSION/share/hadoop/common/lib/ && \
  ln -s /opt/postgresql-$POSTGRES_CONNECTOR_VERSION.jar /opt/apache-hive-metastore-$HIVE_VERSION-bin/lib/

# FROM eclipse-temurin:21.0.3_9-jre-ubi9-minimal AS run
FROM openjdk:22-ea-29-jdk-slim AS run

ARG UID=1000
ARG HADOOP_VERSION
ARG HIVE_VERSION

# Install dependencies
# RUN set -ex; \
    # microdnf update -y; \
    # microdnf -y install procps gettext nc; \
    # microdnf clean all; \
RUN set -ex && apt update && apt install -y netcat-openbsd gettext wget && \
    useradd --no-create-home -s /sbin/nologin -c "" --uid $UID hive

# Set necessary environment variables.
ENV HADOOP_HOME=/opt/hadoop \
    HIVE_HOME=/opt/hive \
    HIVE_VER=$HIVE_VERSION

ENV PATH=$HIVE_HOME/bin:$HADOOP_HOME/bin:$PATH
ENV DATABASE_DRIVER=org.postgresql.Driver
ENV DATABASE_TYPE=postgres
ENV DATABASE_TYPE_JDBC=postgresql
ENV DATABASE_PORT=5432
ENV HADOOP_HEAPSIZE=8192
ENV AWS_SSL_ENABLED=false

COPY --from=env --chown=hive /opt/hadoop-$HADOOP_VERSION $HADOOP_HOME
COPY --from=env --chown=hive /opt/apache-hive-metastore-$HIVE_VERSION-bin $HIVE_HOME

COPY --chown=hive entrypoint.sh /
COPY --chown=hive conf $HIVE_HOME/conf

# Apply Patch
# https://issues.apache.org/jira/browse/HIVE-28487
# https://github.com/apache/hive/pull/5419/changes#diff-88b777790eeadfe79a64b19a087c61935cbd66603d8dac50847245b9a9c3b896
RUN sed -i 's/org\.apache\.hadoop\.hive\.metastore\.tools\.MetastoreSchemaTool/org\.apache\.hadoop\.hive\.metastore\.tools\.schematool\.MetastoreSchemaTool/g' /opt/hive/bin/ext/schemaTool.sh

# Add missing classes from commons
RUN wget --no-verbose https://repo1.maven.org/maven2/commons-collections/commons-collections/3.2.2/commons-collections-3.2.2.jar -O $HIVE_HOME/lib/commons-collections-3.2.2.jar
# Add missing classes from aws
# RUN wget https://repo1.maven.org/maven2/com/amazonaws/aws-java-sdk/1.12.797/aws-java-sdk-1.12.797.jar -O /opt/hadoop/share/hadoop/common/lib/aws-java-sdk-1.12.797.jar
RUN wget --no-verbose https://repo1.maven.org/maven2/software/amazon/awssdk/bundle/2.43.0/bundle-2.43.0.jar -O /opt/hadoop/share/hadoop/common/lib/bundle-2.43.0.jar
RUN ln -s /opt/hadoop/share/hadoop/tools/lib/hadoop-aws* /opt/hadoop/share/hadoop/common/lib/

RUN chmod +x /entrypoint.sh && \
    mkdir -p $HIVE_HOME/data/warehouse && \
    chown hive $HIVE_HOME/data/warehouse

RUN apt remove -y wget curl && apt -y autoremove

USER hive
WORKDIR $HIVE_HOME
EXPOSE 9001 9083

ENTRYPOINT ["sh", "-c", "/entrypoint.sh"]
