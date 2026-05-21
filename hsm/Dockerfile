FROM node:20

# Install SoftHSM2, PKCS#11 tools, and native build deps for pkcs11js
RUN apt-get update && apt-get install -y --no-install-recommends \
    softhsm2 \
    opensc \
    libp11-kit0 \
    python3 \
    make \
    g++ \
    libssl-dev \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Create SoftHSM token directory with correct permissions
RUN mkdir -p /var/lib/softhsm/tokens && chmod 755 /var/lib/softhsm/tokens

WORKDIR /app
COPY api/package.json api/package-lock.json* ./
RUN npm install --production

COPY api/ ./
COPY config/softhsm2.conf /etc/softhsm/softhsm2.conf

ENV SOFTHSM2_CONF=/etc/softhsm/softhsm2.conf
ENV PKCS11_LIB=/usr/lib/softhsm/libsofthsm2.so

EXPOSE 3200
HEALTHCHECK --interval=15s --timeout=5s --retries=3 \
    CMD curl -sf http://localhost:3200/api/keys/health || exit 1

CMD ["node", "kmip-server.js"]
