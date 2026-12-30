FROM public.ecr.aws/d3j8x8q7/olympus-base-rust:latest
WORKDIR /app
COPY . .
ENV CARGO_HOME=/opt/cargo RUSTUP_HOME=/opt/rustup RUSTUP_TOOLCHAIN=1.98.1 CARGO_TARGET_DIR=/opt/nu-target CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 CARGO_TERM_COLOR=never TMPDIR=/tmp SHELL=/bin/sh

# The build target lives outside /app: a debug build of nushell and its test binaries is several GB.
RUN rustup toolchain install 1.98.1 --profile minimal --component clippy,rustfmt \
 && rustup default 1.98.1 \
 && git config --system safe.directory /app \
 && ln -sfn "$(rustc --print sysroot)" /usr/local/lib/nu-rust \
 && CARGO_TARGET_DIR=/tmp/nextest-build cargo install --locked cargo-nextest@0.9.72 --root /usr/local \
 && rm -rf /tmp/nextest-build \
 && cargo fetch --locked \
 && cargo nextest run --locked --no-run -p nu-protocol -p nu-command -p nu-cmd-lang \
 && mkdir -p /out /opt/cargo/git \
 && touch /opt/cargo/config.toml \
 && ln -sfn config.toml /opt/cargo/config \
 && chown -h root:root /opt/cargo/config /opt/cargo/config.toml \
 && chmod 644 /opt/cargo/config.toml \
 && chmod 1777 /out /opt/cargo \
 && chmod -R go-w /opt/rustup /usr/local/bin/cargo-nextest \
 && chmod -R a+rwX /app /opt/nu-target /opt/cargo/registry /opt/cargo/git \
 && find /opt/cargo -maxdepth 1 -type f -name '.*' -exec chmod a+rw {} \;
ENV CARGO_NET_OFFLINE=true
CMD ["/bin/bash"]
