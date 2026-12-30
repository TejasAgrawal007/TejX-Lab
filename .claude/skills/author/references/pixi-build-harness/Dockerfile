FROM public.ecr.aws/d3j8x8q7/olympus-base-rust:latest

WORKDIR /app
COPY . .

ENV CARGO_HOME=/opt/cargo \
    RUSTUP_HOME=/opt/rustup \
    RUSTUP_TOOLCHAIN=1.100.0 \
    CARGO_TARGET_DIR=/app/target \
    CARGO_PROFILE_DEV_DEBUG=0 \
    CARGO_INCREMENTAL=0 \
    CARGO_TERM_COLOR=never \
    TMPDIR=/tmp \
    TZ=UTC

# The toolchain matches the rust-toolchain file. Every crate is fetched here and the test targets are
# compiled once, so the container builds and tests offline.
# The target directory and the cargo home stay writable for whichever uid runs the tests.
RUN rustup toolchain install 1.100.0 --profile minimal --component clippy,rustfmt \
 && git config --system --add safe.directory /app \
 && cargo fetch --locked \
 && cargo build --locked -p pixi \
 && cargo test --locked --no-run -p pixi_command_dispatcher \
 && cargo test --locked --no-run -p pixi \
 && chown -R 1000:1000 /app /opt/cargo \
 && chmod -R a+rwX /app /opt/cargo \
 && mkdir -p /out \
 && chmod 1777 /out

ENV CARGO_NET_OFFLINE=true

CMD ["/bin/bash"]
