# syntax=docker/dockerfile:1
FROM python:3.15-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# All dependencies ship as wheels - no compiler in the image.
COPY requirements.txt requirements-postgres.txt ./
RUN pip install -r requirements.txt -r requirements-postgres.txt

# Unprivileged user; app code is read-only for it, only data/ and logs/ are writable.
RUN groupadd --system app && useradd --system --gid app --home-dir /app --shell /usr/sbin/nologin app
COPY --chown=root:root app ./app
COPY --chown=root:root scripts ./scripts
RUN mkdir -p data logs && chown app:app data logs && chmod 700 data

USER app
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health',timeout=4).status==200 else 1)"

# Single worker on purpose: the fleet simulation lives in this process.
# Proxy headers (client IP for rate limits) are trusted only from FORWARDED_ALLOW_IPS.
# Default 127.0.0.1 = trust nobody else; docker-compose widens it because only nginx can reach this port.
ENV FORWARDED_ALLOW_IPS=127.0.0.1
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "1", \
     "--proxy-headers", "--no-server-header", "--ws-max-size", "65536"]
