# The server for the public machine. Built from the main folder: docker build -f server/Dockerfile .
FROM python:3.12-slim-trixie AS build
COPY --from=ghcr.io/astral-sh/uv:0.14.0 /uv /bin/uv
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=never
WORKDIR /edrak
# First only what the packages need, so that a change of our own code does not download them again.
COPY pyproject.toml uv.lock ./
COPY ai/pyproject.toml ai/
COPY server/pyproject.toml server/
COPY listener/pyproject.toml listener/
RUN uv sync --locked --no-dev --package edrak-server --no-install-workspace
COPY ai ai
COPY server server
RUN uv sync --locked --no-dev --package edrak-server --no-editable

FROM python:3.12-slim-trixie
RUN useradd --uid 10001 --no-create-home edrak && install -d -o edrak -m 700 /var/lib/edrak/notes /var/lib/edrak/keys \
    && install -d /var/lib/edrak/releases
COPY --from=build /edrak/.venv /edrak/.venv
# The settings of Alembic stand in pyproject.toml.
COPY server/pyproject.toml /edrak/server/
COPY server/migrations /edrak/server/migrations
COPY server/data/protected_brands.json /edrak/server/data/
ENV PATH=/edrak/.venv/bin:$PATH PYTHONUNBUFFERED=1 ORT_DISABLE_TELEMETRY=1 EDRAK_NOTE_DIR=/var/lib/edrak/notes \
    EDRAK_QUEUE_KEY_DIR=/var/lib/edrak/keys EDRAK_RELEASES_DIR=/var/lib/edrak/releases \
    EDRAK_BRANDS_FILE=/edrak/server/data/protected_brands.json
WORKDIR /edrak/server
USER edrak
EXPOSE 8000
# One process only: who is connected is known in its memory. Only Caddy can reach it, so its word about the address of
# a phone is taken.
CMD ["uvicorn", "edrak_server.main:app", "--host", "0.0.0.0", "--port", "8000", "--ws-max-size", "65536", \
     "--proxy-headers", "--forwarded-allow-ips", "*", "--no-server-header"]
