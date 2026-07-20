# syntax=docker/dockerfile:1.7

ARG BUILD_IMAGE=ubuntu:20.04
ARG RUNTIME_IMAGE=public.ecr.aws/debian/debian:unstable

FROM ${BUILD_IMAGE} AS builder

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC

RUN apt-get update \
    && apt-get install -y --no-install-recommends locales software-properties-common ca-certificates curl \
    && locale-gen en_US.UTF-8 \
    && add-apt-repository -y ppa:ubuntu-toolchain-r/test \
    && apt-get update \
    && rm -rf /var/lib/apt/lists/*

ENV LC_ALL=en_US.UTF-8
ENV LANG=en_US.UTF-8

ARG BAZEL_VERSION=6.2.0
ARG TYPESENSE_VERSION=30.2-crashfixes

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        g++-10 \
        git \
        lld \
        m4 \
        make \
        moreutils \
        patch \
        perl \
        pkg-config \
        python3-distutils \
        python3 \
        unzip \
        wget \
        xz-utils \
        zip \
        zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN ln -sf /usr/bin/python3 /usr/local/bin/python

RUN update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-10 30 \
    && update-alternatives --install /usr/bin/g++ g++ /usr/bin/g++-10 30 \
    && update-alternatives --install /usr/bin/cc cc /usr/bin/gcc 30 \
    && update-alternatives --set cc /usr/bin/gcc \
    && update-alternatives --install /usr/bin/c++ c++ /usr/bin/g++ 30 \
    && update-alternatives --set c++ /usr/bin/g++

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
    set -eux; \
    build_flags="$(if [ "$(dpkg --print-architecture)" = "arm64" ]; then echo "--arm"; else echo ""; fi) --jobs=$(nproc)"; \
    TYPESENSE_VERSION="${TYPESENSE_VERSION}" TYPESENSE_TARGET=typesense-server /bin/bash ci_build_v2.sh ${build_flags}; \
    install -D -m 0755 dist/typesense-server /out/typesense-server

FROM ${RUNTIME_IMAGE} AS runtime

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /out/typesense-server /opt/typesense-server

EXPOSE 8108
STOPSIGNAL SIGINT
ENTRYPOINT ["/opt/typesense-server"]
