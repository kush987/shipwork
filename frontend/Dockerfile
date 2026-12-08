# The website as a container (used when Front Door is off): nginx serves the React build and forwards
# /api/run/* and /api/* to the backend apps named in RUNTIME_UPSTREAM / API_UPSTREAM.

FROM node:24-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

# Unprivileged variant: runs as a non-root user and listens on 8080.
FROM nginxinc/nginx-unprivileged:1.27-alpine
# Rendered with envsubst at start (only ${API_UPSTREAM} / ${RUNTIME_UPSTREAM}; nginx's own $vars are kept).
COPY nginx.conf.template /etc/nginx/templates/default.conf.template
ENV NGINX_ENVSUBST_FILTER="^(API|RUNTIME)_UPSTREAM$" \
    API_UPSTREAM=localhost:3000 \
    RUNTIME_UPSTREAM=localhost:3000
COPY --from=build /app/dist /usr/share/nginx/html
EXPOSE 8080
