FROM public.ecr.aws/d3j8x8q7/olympus-base-go:latest

WORKDIR /app
COPY . .

# go.mod asks for Go 1.25, which the base image's own Go satisfies. GOTOOLCHAIN=local forbids a download at run time.
ENV GOPATH=/go \
    GOMODCACHE=/go/pkg/mod \
    GOCACHE=/go/.cache/go-build \
    GOTOOLCHAIN=local \
    GOFLAGS=-buildvcs=false \
    TMPDIR=/tmp \
    TZ=UTC

# ruby, groff and col regenerate the man page; golangci-lint is the version the project's own CI runs.
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ruby groff bsdextrautils \
 && rm -rf /var/lib/apt/lists/* \
 && curl -fsSL --retry 5 https://github.com/golangci/golangci-lint/releases/download/v2.12.2/golangci-lint-2.12.2-linux-amd64.tar.gz -o /tmp/lint.tgz \
 && echo '8df580d2670fed8fa984aac0507099af8df275e665215f5c7a2ae3943893a553  /tmp/lint.tgz' | sha256sum -c - \
 && tar -xzf /tmp/lint.tgz -C /usr/local/bin --strip-components=1 golangci-lint-2.12.2-linux-amd64/golangci-lint \
 && rm /tmp/lint.tgz

# Every module is fetched and every package and test program compiled once, so the container works offline.
# The caches and the tree stay writable for whichever user runs the tests.
RUN git config --system --add safe.directory '*' \
 && go mod download \
 && go build -o mlr ./cmd/mlr \
 && go test -c -o /dev/null ./pkg/... \
 && chmod -R a+rwX /app /go \
 && mkdir -p /out \
 && chmod 1777 /out

ENV GOPROXY=off

CMD ["/bin/bash"]
