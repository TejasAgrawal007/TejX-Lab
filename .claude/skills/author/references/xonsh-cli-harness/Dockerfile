FROM public.ecr.aws/d3j8x8q7/olympus-base-python:latest
WORKDIR /app
COPY . .
ENV VIRTUAL_ENV=/opt/venv PATH=/opt/venv/bin:$PATH PIP_NO_CACHE_DIR=1 UV_NO_CACHE=1 \
    PYTHONDONTWRITEBYTECODE=1 TMPDIR=/tmp TZ=UTC LC_ALL=C.UTF-8
RUN git config --system safe.directory '*' \
 && git config --system user.name "Xonsh Dev" \
 && git config --system user.email "dev@example.com" \
 && uv venv /opt/venv --python python3 \
 && uv pip install --python /opt/venv/bin/python \
      setuptools==84.2.1 wheel==0.48.0 \
      pytest==9.2.0 pytest-cov==7.1.0 pytest-mock==3.17.0 pytest-timeout==2.4.0 \
      pytest-subprocess==1.6.0 pytest-rerunfailures==16.7 coverage==7.18.0 \
      prompt-toolkit==3.0.53 pygments==2.21.1 pyte==0.8.2 virtualenv==21.19.0 \
      requests==2.34.2 restructuredtext-lint==2.0.2 \
 && uv pip install --python /opt/venv/bin/python --no-build-isolation --no-deps -e . \
 && rm -f xonsh/parser_table.py xonsh/completion_parser_table.py \
 && /opt/venv/bin/python -m xonsh --no-rc -c "echo ready" \
 && mkdir -p /out && chmod 1777 /out \
 && chmod -R a+rwX /app
# xonsh reads the current user's name at startup, also for a uid without a passwd entry
RUN printf '%s\n' \
      'import os, pwd' \
      '_getpwuid = pwd.getpwuid' \
      'def getpwuid(uid):' \
      '    try:' \
      '        return _getpwuid(uid)' \
      '    except KeyError:' \
      '        if uid != os.getuid():' \
      '            raise' \
      '        home = os.environ.get("HOME", "/tmp")' \
      '        return pwd.struct_passwd(("user", "x", uid, os.getgid(), "", home, "/bin/sh"))' \
      'pwd.getpwuid = getpwuid' \
      > "$(/opt/venv/bin/python -c 'import site; print(site.getsitepackages()[0])')/sitecustomize.py"
CMD ["/bin/bash"]
