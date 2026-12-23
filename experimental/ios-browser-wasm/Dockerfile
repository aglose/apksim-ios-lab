# Multi-platform container for apksim iOS Browser Simulator Prototype
# Runs on Linux, macOS, or Windows (amd64 & arm64) with zero macOS / CoreSimulator requirement.
# Optionally set APKSIM_BEAM_URL to bridge unmodified native .ipa/.app.zip binaries to a remote macOS worker.

FROM node:22-alpine

WORKDIR /app

COPY package.json server.mjs ./
COPY public/ ./public/

ENV HOST=0.0.0.0
ENV PORT=8090
ENV APKSIM_BEAM_URL=""

EXPOSE 8090

CMD ["node", "server.mjs"]
