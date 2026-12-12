# ---- Étage 1 : build ----
FROM python:3.12-slim AS build

# On récupère le binaire uv depuis son image officielle, à une version figée
COPY --from=ghcr.io/astral-sh/uv:0.9.2 /uv /bin/uv

# Réglages uv adaptés au conteneur
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app

# D'abord les dépendances, SANS le code : cette couche est mise en cache
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-install-project --no-dev

# Ensuite seulement, le code de l'application
COPY app/ ./app/
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev

# ---- Étage 2 : image finale ----
FROM python:3.12-slim AS final

# Un utilisateur non privilégié, créé pour l'occasion
RUN useradd --create-home --uid 1000 appuser

# curl, nécessaire au HEALTHCHECK
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# On copie l'environnement construit à l'étage 1, et rien d'autre
COPY --from=build --chown=appuser:appuser /app /app
COPY --chown=appuser:appuser app/ ./app/

# L'environnement virtuel doit être dans le PATH
ENV PATH="/app/.venv/bin:$PATH" \
    HF_HOME=/home/appuser/.cache/huggingface

# On bascule sur l'utilisateur non privilégié
USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=40s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

ENTRYPOINT ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]