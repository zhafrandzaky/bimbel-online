# Tahap 1: pasang dependensi produksi saja
FROM node:22-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

# Tahap 2: image akhir, hanya berisi kode aplikasi dan dependensi
FROM node:22-alpine
ENV NODE_ENV=production HOST=0.0.0.0 PORT=4001 DATA_DIR=/app/data-app
WORKDIR /app
COPY --from=deps --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src ./src
COPY --chown=node:node lib ./lib
COPY --chown=node:node data ./data
COPY --chown=node:node public ./public
RUN mkdir -p /app/data-app && chown node:node /app/data-app
# jalankan sebagai user biasa, bukan root
USER node
EXPOSE 4001
HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:4001/health || exit 1
CMD ["node", "src/app.js"]
