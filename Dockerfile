# -bookworm pins the Debian release (not just floating slim): keeps the build
# reproducible and guarantees gosu stays in the default apt repo. The Python
# minor must match .python-version (tests/test_python_pin.py enforces it).
FROM python:3.11-slim-bookworm
WORKDIR /app
# gosu lets the entrypoint chown the (root-owned) Fly volume as root, then drop
# to a non-root user for the app itself.
RUN apt-get update \
    && apt-get install -y --no-install-recommends gosu \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 appuser
# Runtime dependencies from uv.lock, the same lock the Makefile and CI sync. The
# venv lives outside /app, root-owned, so the app user can't change its own deps.
# uv itself comes from its pinned image and is the only build tool needed.
COPY --from=ghcr.io/astral-sh/uv:0.12.18 /uv /bin/uv
ENV UV_PROJECT_ENVIRONMENT=/opt/venv \
    UV_PYTHON_DOWNLOADS=never \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    PATH=/opt/venv/bin:$PATH
COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --locked --no-dev --no-cache
COPY . .
RUN chown -R appuser:appuser /app
EXPOSE 8050
# Entrypoint starts as root only to chown /data, then execs the app as appuser.
ENTRYPOINT ["/app/docker-entrypoint.sh"]
CMD ["gunicorn", "app:server", "--config", "gunicorn.conf.py"]
