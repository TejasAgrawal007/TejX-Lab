FROM public.ecr.aws/d3j8x8q7/olympus-base-python:latest

WORKDIR /app
COPY . .

ENV UV_PROJECT_ENVIRONMENT=/opt/prefect-venv \
    VIRTUAL_ENV=/opt/prefect-venv \
    PATH=/opt/prefect-venv/bin:$PATH

RUN git config --system --add safe.directory /app \
    && uv sync --frozen --no-cache --python /usr/local/bin/python3.12 \
    && python -c "import prefect, prefect.server.api.server, pytest, xdist" \
    && test -r tests/server/models/test_deployments.py \
    && test -r tests/cli/test_deploy.py \
    && mkdir -p /out \
    && chmod 1777 /out \
    && chmod -R a+rwX /app \
    && chmod -R a+rX /opt/prefect-venv

ENV UV_OFFLINE=1 \
    DO_NOT_TRACK=1 \
    TMPDIR=/tmp

CMD ["/bin/bash"]
