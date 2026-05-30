ARG BASE_IMAGE=debian:bookworm-slim

FROM ${BASE_IMAGE} AS microsocks-builder

ARG MICROSOCKS_REF=master

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates git make gcc libc6-dev; \
    git clone https://github.com/rofl0r/microsocks.git /tmp/microsocks; \
    cd /tmp/microsocks; \
    git checkout "${MICROSOCKS_REF}"; \
    make; \
    install -m 755 microsocks /usr/local/bin/microsocks

FROM ${BASE_IMAGE}

ARG WARP_VERSION
ARG MICROSOCKS_REF=master
ARG COMMIT_SHA
ARG TARGETPLATFORM

LABEL org.opencontainers.image.authors="cmj2002"
LABEL org.opencontainers.image.url="https://github.com/cmj2002/warp-docker"
LABEL WARP_VERSION=${WARP_VERSION}
LABEL MICROSOCKS_REF=${MICROSOCKS_REF}
LABEL COMMIT_SHA=${COMMIT_SHA}

COPY entrypoint.sh /entrypoint.sh
COPY ./healthcheck /healthcheck
COPY --from=microsocks-builder /usr/local/bin/microsocks /usr/bin/microsocks

# install dependencies
RUN set -eux; \
    case "${TARGETPLATFORM:-linux/amd64}" in \
      "linux/amd64"|"linux/arm64") ;; \
      *) echo "Unsupported TARGETPLATFORM: ${TARGETPLATFORM}" && exit 1 ;; \
    esac; \
    echo "Building for ${TARGETPLATFORM:-linux/amd64} with microsocks ${MICROSOCKS_REF}"; \
    apt-get update; \
    apt-get upgrade -y; \
    apt-get install -y --no-install-recommends ca-certificates curl gnupg lsb-release sudo jq ipcalc; \
    curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg | gpg --yes --dearmor --output /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg; \
    echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ $(lsb_release -cs) main" | tee /etc/apt/sources.list.d/cloudflare-client.list && \
    apt-get update; \
    apt-get install -y --no-install-recommends cloudflare-warp; \
    apt-get clean; \
    apt-get autoremove -y; \
    rm -rf /var/lib/apt/lists/*; \
    chmod +x /entrypoint.sh; \
    chmod +x /healthcheck/index.sh; \
    useradd -m -s /bin/bash warp; \
    echo "warp ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/warp

USER warp

# Accept Cloudflare WARP TOS
RUN mkdir -p /home/warp/.local/share/warp && \
    echo -n 'yes' > /home/warp/.local/share/warp/accepted-tos.txt

ENV MICROSOCKS_ARGS="-p 1080"
ENV WARP_SLEEP=2
ENV REGISTER_WHEN_MDM_EXISTS=
ENV WARP_LICENSE_KEY=
ENV BETA_FIX_HOST_CONNECTIVITY=
ENV WARP_ENABLE_NAT=

HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
  CMD /healthcheck/index.sh

ENTRYPOINT ["/entrypoint.sh"]
