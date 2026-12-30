FROM public.ecr.aws/d3j8x8q7/olympus-base-jvm:latest

WORKDIR /app
COPY . .

ENV JAVA_HOME=/opt/jdk-25 \
    PATH=/opt/jdk-25/bin:/opt/maven/bin:$PATH \
    APICURIO_M2=/opt/m2 \
    MAVEN_ARGS=-Dmaven.repo.local=/opt/m2 \
    MAVEN_USER_HOME=/opt/mvnw \
    TMPDIR=/tmp \
    TZ=UTC \
    LC_ALL=C.UTF-8 \
    LANG=C.UTF-8

RUN test -x "$JAVA_HOME/bin/javac" && \
    curl -fLsS -o /tmp/maven.tgz --retry 3 --retry-all-errors --connect-timeout 20 --max-time 300 \
        https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.11/apache-maven-3.9.11-bin.tar.gz && \
    echo 'bcfe4fe305c962ace56ac7b5fc7a08b87d5abd8b7e89027ab251069faebee516b0ded8961445d6d91ec1985dfe30f8153268843c89aa392733d1a3ec956c9978  /tmp/maven.tgz' | sha512sum -c - && \
    mkdir -p /opt/maven && tar -xzf /tmp/maven.tgz -C /opt/maven --strip-components=1 && rm /tmp/maven.tgz && \
    printf '%s\n' '<settings><mirrors><mirror><id>eclipse-to-central</id>' '<mirrorOf>jgit-repository</mirrorOf>' '<url>https://repo.maven.apache.org/maven2</url></mirror></mirrors></settings>' > /opt/maven/conf/settings.xml && \
    git config --system --add safe.directory '*' && \
    git config --system user.email dev@localhost && git config --system user.name dev

RUN curl -fLsS -o /tmp/kiota.zip --retry 3 --retry-all-errors --connect-timeout 20 --max-time 300 \
        https://github.com/microsoft/kiota/releases/download/v1.35.0/linux-x64.zip && \
    echo '8ca042683665f48cc6df1cbe6ff2c850d18f74ad0a1035a406eb486e192f50bc  /tmp/kiota.zip' | sha256sum -c - && \
    mkdir -p /opt/m2/.cache/kiota-binary/linux-x86_64/1.35.0 && \
    python3 -m zipfile -e /tmp/kiota.zip /opt/m2/.cache/kiota-binary/linux-x86_64/1.35.0 && \
    chmod 755 /opt/m2/.cache/kiota-binary/linux-x86_64/1.35.0/kiota && rm /tmp/kiota.zip

RUN ./mvnw -B -v || { sleep 5; ./mvnw -B -v; }

RUN warm_maven() { mvn -B -ntp "$@" || { sleep 5; mvn -B -ntp -U "$@"; }; }; \
    set -eu; \
    warm_maven -Pexternal-repos -Dlocal -pl app -am install -DskipTests; \
    warm_maven -Dlocal -pl app io.quarkus:quarkus-maven-plugin:3.40.2:go-offline; \
    printf '%s\n' '<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion>' \
        '<groupId>local.build</groupId><artifactId>cache</artifactId><version>1</version>' \
        '<dependencies><dependency><groupId>${cache.group}</groupId><artifactId>${cache.name}</artifactId>' \
        '<version>${cache.version}</version></dependency></dependencies></project>' > /tmp/dependency-cache.pom; \
    cache_dependency() { warm_maven -f /tmp/dependency-cache.pom "-Dcache.group=$1" "-Dcache.name=$2" \
        "-Dcache.version=$3" org.apache.maven.plugins:maven-dependency-plugin:3.8.1:resolve; }; \
    cache_dependency org.apache.maven.surefire surefire-junit-platform 3.5.2; \
    cache_dependency org.junit.platform junit-platform-launcher 6.1.3; \
    cache_dependency org.junit.platform junit-platform-commons 1.9.3; \
    rm /tmp/dependency-cache.pom; \
    find /opt/m2 -name _remote.repositories -delete; \
    mvn -B -ntp -o -Dlocal -pl app -am test-compile; \
    mkdir -p /out; chmod 1777 /out; \
    chmod -R a+rwX /opt/m2 /opt/mvnw /app

CMD ["/bin/bash"]
