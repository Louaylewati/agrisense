# Build context: the repository root (the npm workspace lockfile lives there).
FROM node:24-alpine AS build
WORKDIR /repo
COPY package.json package-lock.json ./
COPY apps/dashboard/package.json apps/dashboard/package.json
COPY apps/backend/package.json apps/backend/package.json
RUN npm ci --workspace dashboard --include-workspace-root=false
COPY apps/dashboard apps/dashboard
RUN npm run build --workspace dashboard

FROM nginxinc/nginx-unprivileged:1.29-alpine
COPY --chown=101:101 apps/dashboard/docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build --chown=101:101 /repo/apps/dashboard/dist/dashboard/browser /usr/share/nginx/html
EXPOSE 8080
