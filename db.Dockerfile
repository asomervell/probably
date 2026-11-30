# Optional PostgreSQL image with BM25 search. The default Compose stack uses
# official PostgreSQL and the application's built-in full-text-search fallback.
FROM postgres:18-alpine

ARG PG_TEXTSEARCH_VERSION=v1.6.0
RUN apk add --no-cache --virtual .build-deps git make gcc musl-dev

# Disable optional LLVM bitcode generation instead of relying on a hard-coded
# clang major version from a previous PostgreSQL base image.
RUN git clone --depth 1 --branch "$PG_TEXTSEARCH_VERSION" \
      https://github.com/timescale/pg_textsearch.git /tmp/pg_textsearch && \
    make -C /tmp/pg_textsearch USE_PGXS=1 with_llvm=no && \
    make -C /tmp/pg_textsearch USE_PGXS=1 with_llvm=no install && \
    rm -rf /tmp/pg_textsearch && \
    apk del .build-deps
