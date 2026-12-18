FROM node:24.24.0-alpine
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund
COPY start.mjs ./
USER node
CMD ["node", "start.mjs"]
