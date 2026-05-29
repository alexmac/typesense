# syntax=docker/dockerfile:1.7

ARG DEBIAN_IMAGE=public.ecr.aws/debian/debian:unstable

FROM ${DEBIAN_IMAGE} AS builder

ENV DEBIAN_FRONTEND=noninteractive
ENV LC_ALL=C.UTF-8
ENV LANG=C.UTF-8

ARG BAZEL_VERSION=6.2.0
ARG TYPESENSE_VERSION=30.2-crashfixes

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        build-essential \
        ca-certificates \
        curl \
        file \
        git \
        libcurl4-openssl-dev \
        libicu-dev \
        libssl-dev \
        libsnappy-dev \
        lld \
        m4 \
        openjdk-17-jdk-headless \
        patch \
        perl \
        pkg-config \
        python3 \
        unzip \
        xz-utils \
        zip \
        zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN ln -sf /usr/bin/python3 /usr/local/bin/python

RUN set -eux; \
    arch="$(dpkg --print-architecture)"; \
    case "${arch}" in \
        amd64) bazel_arch="x86_64" ;; \
        arm64) bazel_arch="arm64" ;; \
        *) echo "Unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac; \
    curl -fsSL -o /usr/local/bin/bazel "https://github.com/bazelbuild/bazel/releases/download/${BAZEL_VERSION}/bazel-${BAZEL_VERSION}-linux-${bazel_arch}"; \
    chmod +x /usr/local/bin/bazel; \
    bazel --version

WORKDIR /src/typesense
COPY . .

RUN --mount=type=cache,target=/root/.cache/bazel \
    bazel build \
        --copt=-Wno-error=unterminated-string-initialization \
        --conlyopt=-D_GNU_SOURCE \
        --conlyopt=-std=gnu17 \
        --cxxopt=-include \
        --cxxopt=cstdint \
        --linkopt=-Wl,--allow-multiple-definition \
        --define=TYPESENSE_VERSION=\"${TYPESENSE_VERSION}\" \
        //:typesense-server \
    && install -D -m 0755 bazel-bin/typesense-server /out/typesense-server

FROM ${DEBIAN_IMAGE} AS runtime

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /out/typesense-server /opt/typesense-server

EXPOSE 8108
STOPSIGNAL SIGINT
ENTRYPOINT ["/opt/typesense-server"]
