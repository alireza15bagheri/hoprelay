# HopRelay single-image build: API, Celery worker, and Celery Beat share this
# image and differ only by container command/args.
#
# Pinned bases:
#   python:3.12-slim-bookworm@sha256:632b142d1919e68b62ff253ce73cec78dc0ea7ae7809f096f50e36311ac3d0b2
#   ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f

FROM ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f AS uv

# Builder: resolve the committed lockfile into a self-contained core-only venv.
FROM python:3.12-slim-bookworm@sha256:632b142d1919e68b62ff253ce73cec78dc0ea7ae7809f096f50e36311ac3d0b2 AS builder

COPY --from=uv /uv /uvx /bin/

ENV UV_COMPILE_BYTECODE=0 \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/opt/venv

WORKDIR /app

COPY pyproject.toml uv.lock .python-version ./

RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev --no-install-project

# Runtime source: derive a minimal Python 3.12 runtime from the same pinned
# Python base. The final scratch stage copies only runtime files, so no
# package manager, shell, build tools, or apt lists ship in the image.
FROM python:3.12-slim-bookworm@sha256:632b142d1919e68b62ff253ce73cec78dc0ea7ae7809f096f50e36311ac3d0b2 AS runtime-source

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends tini; \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/*; \
    echo 'hoprelay:x:10001:10001:HopRelay:/home/hoprelay:/usr/sbin/nologin' >> /etc/passwd; \
    echo 'hoprelay:x:10001:' >> /etc/group; \
    mkdir -p /home/hoprelay /runtime-libs /tmp; \
    chown 10001:10001 /home/hoprelay; \
    chmod 1777 /tmp; \
    rm -rf \
        /usr/local/lib/python3.12/site-packages/pip \
        /usr/local/lib/python3.12/site-packages/pip-*.dist-info \
        /usr/local/lib/python3.12/ensurepip \
        /usr/local/lib/python3.12/idlelib \
        /usr/local/lib/python3.12/tkinter \
        /usr/local/lib/python3.12/turtledemo \
        /usr/local/lib/python3.12/config-3.12-x86_64-linux-gnu \
        /usr/local/lib/python3.12/lib-dynload/_tkinter*.so \
        /usr/local/lib/python3.12/lib-dynload/_test*.so \
        /usr/local/lib/python3.12/lib-dynload/xxlimited*.so; \
    rm -f \
        /usr/local/bin/pip* \
        /usr/local/bin/idle* \
        /usr/local/bin/2to3* \
        /usr/local/bin/pydoc* \
        /usr/local/bin/python3-config \
        /usr/local/bin/python3.12-config; \
    rm -rf /usr/local/include; \
    for lib in \
        libbz2.so.1.0 \
        libc.so.6 \
        libcom_err.so.2 \
        libcrypt.so.1 \
        libcrypto.so.3 \
        libdb-5.3.so \
        libdl.so.2 \
        libffi.so.8 \
        libgcc_s.so.1 \
        libgdbm.so.6 \
        libgssapi_krb5.so.2 \
        libk5crypto.so.3 \
        libkeyutils.so.1 \
        libkrb5.so.3 \
        libkrb5support.so.0 \
        liblzma.so.5 \
        libm.so.6 \
        libncursesw.so.6 \
        libnsl.so.2 \
        libnss_dns.so.2 \
        libnss_files.so.2 \
        libpanelw.so.6 \
        libpcre2-8.so.0 \
        libpthread.so.0 \
        libreadline.so.8 \
        libresolv.so.2 \
        librt.so.1 \
        libselinux.so.1 \
        libsqlite3.so.0 \
        libssl.so.3 \
        libtinfo.so.6 \
        libtirpc.so.3 \
        libuuid.so.1 \
        libz.so.1; do \
        cp -L "/usr/lib/x86_64-linux-gnu/${lib}" "/runtime-libs/${lib}"; \
    done; \
    cp -L /usr/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2 /runtime-libs/ld-linux-x86-64.so.2

FROM scratch AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app \
    PATH=/opt/venv/bin:/usr/local/bin:/usr/bin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=UTC \
    HOME=/tmp \
    TMPDIR=/tmp \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt \
    SSL_CERT_DIR=/etc/ssl/certs

WORKDIR /app

COPY --from=runtime-source /usr/local/bin/ /usr/local/bin/
COPY --from=runtime-source /usr/local/lib/libpython3.12.so.1.0 /usr/local/lib/
COPY --from=runtime-source /usr/local/lib/python3.12/ /usr/local/lib/python3.12/
COPY --from=builder /opt/venv/ /opt/venv/

COPY --from=runtime-source /runtime-libs/ /usr/lib/x86_64-linux-gnu/
COPY --from=runtime-source /runtime-libs/ld-linux-x86-64.so.2 /lib64/ld-linux-x86-64.so.2
COPY --from=runtime-source /usr/bin/tini /usr/bin/tini
COPY --from=runtime-source /usr/bin/id /usr/bin/id

COPY --from=runtime-source /etc/passwd /etc/passwd
COPY --from=runtime-source /etc/group /etc/group
COPY --from=runtime-source /etc/nsswitch.conf /etc/nsswitch.conf
COPY --from=runtime-source /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=runtime-source /etc/ssl/openssl.cnf /etc/ssl/openssl.cnf
COPY --from=runtime-source /usr/lib/ssl/ /usr/lib/ssl/
COPY --from=runtime-source /usr/share/zoneinfo/ /usr/share/zoneinfo/
COPY --from=runtime-source /tmp/ /tmp/

COPY app/ /app/app/

USER 10001:10001

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
