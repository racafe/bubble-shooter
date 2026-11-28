# Multi-stage Dockerfile for Bubble Shooter

# Stage 1: Build
FROM node:22-alpine AS builder

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm ci

# Copy source files
COPY . .

# Build the application
RUN npm run build

# Stage 2: Production dependencies (installed in a stage that still has npm)
FROM node:22-alpine AS prod-deps

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install production dependencies (ws is needed for server)
RUN npm ci --omit=dev

# Stage 3: Production - WebSocket Server
FROM node:22-alpine AS websocket-server

WORKDIR /app

# The server only runs `node`. npm, corepack and yarn ship their own dependency trees
# (tar, pacote, sigstore, glob...), which image scans flag, so they are removed here.
# `apk upgrade` picks up OS fixes (openssl, musl, zlib) newer than the base image.
RUN apk upgrade --no-cache \
  && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
     /usr/local/bin/corepack /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-v*

COPY package.json ./
COPY --from=prod-deps /app/node_modules ./node_modules

# Copy server files (including healthcheck)
COPY server ./server

# Expose WebSocket port
EXPOSE 3000

# Start WebSocket server
CMD ["node", "server/index.js"]

# Stage 4: Production - Web Server
FROM node:22-alpine AS web-server

WORKDIR /app

# Install serve for static file serving, then drop npm, corepack and yarn:
# nothing uses them at runtime (see the WebSocket stage).
RUN apk upgrade --no-cache \
  && npm install -g serve \
  && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
     /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
     /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-v* /root/.npm

# Copy built files from builder
COPY --from=builder /app/dist ./dist
COPY serve.json ./serve.json

# Expose web server port
EXPOSE 5173

# Start static file server
CMD ["serve", "dist", "-l", "5173"]
