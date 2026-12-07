# syntax=docker/dockerfile:1

# =============================================================================
# STAGE 1: Builder (must match Distroless Debian 13 + Python 3.13 ABI)
# =============================================================================
ARG PYTHON_VERSION=3.13-slim-trixie
FROM python:${PYTHON_VERSION} AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

# Uncomment if any Python packages need C compilation (e.g. Pillow, cryptography)
# Note: For Postgres, prefer 'psycopg[binary]' or 'psycopg2-binary' in requirements.txt
# so libpq is bundled in the wheel (distroless has no apt/libpq5).
# RUN apt-get update && apt-get install -y --no-install-recommends \
#     gcc \
#     libc6-dev \
#     && rm -rf /var/lib/apt/lists/*

# Symlink /usr/local/bin/python -> /usr/bin/python so the venv's internal
# links match the Python location inside gcr.io/distroless/python3-debian13
RUN ln -sf /usr/local/bin/python /usr/bin/python && \
    /usr/bin/python -m venv /opt/venv

ENV PATH="/opt/venv/bin:$PATH"

# Install ONLY production dependencies (skip .pyc & remove pip to save space)
COPY requirements.txt ./
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --no-compile -r requirements.txt && \
    pip uninstall -y pip

# Empty directory used to initialize writable app folders in the shell-less runtime
RUN mkdir -p /tmp/empty

# =============================================================================
# STAGE 2: Distroless Production Runtime
# =============================================================================
FROM gcr.io/distroless/python3-debian13:nonroot AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH"

WORKDIR /app

# Copy pre-built virtual environment from builder
COPY --from=builder /opt/venv /opt/venv

# Copy codebase owned by root (0) with group nonroot (65532) so app cannot modify source
COPY --chown=0:65532 . /app

# Create writable static/media directories owned by nonroot (65532:65532)
COPY --from=builder --chown=65532:65532 /tmp/empty /app/staticfiles
COPY --from=builder --chown=65532:65532 /tmp/empty /app/media

# Copy Python entrypoint (replaces entrypoint.sh)
COPY --chown=0:65532 backend/entrypoint.py /entrypoint.py

# Explicitly run as distroless nonroot UID/GID (65532)
USER 65532:65532

EXPOSE 8000

# Must use JSON exec form (distroless has no /bin/sh)
# HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
#     CMD ["/opt/venv/bin/python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8000/health/')"]

ENTRYPOINT ["/opt/venv/bin/python", "/entrypoint.py"]

# Replace 'myproject.wsgi:application' with your actual Django WSGI module path
CMD ["/opt/venv/bin/python", "-m", "gunicorn", "myproject.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "3", "--threads", "2", "--access-logfile", "-", "--error-logfile", "-"]