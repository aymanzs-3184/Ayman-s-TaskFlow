# Stage 1: Build the static site
# Node 24 is the current LTS line (Node 20 reached end of life in April 2026)
FROM node:24-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY . .

# Empty in production = call the API on the same origin (https://<your-domain>/api/...),
# so one image works on any domain. docker-compose passes http://localhost:8080 locally.
ARG VITE_API_URL=""
ENV VITE_API_URL=$VITE_API_URL
RUN npm run build

# Stage 2: Serve with nginx as a NON-root user on port 8080
# (the unprivileged image cannot bind port 80, which needs root)
FROM nginxinc/nginx-unprivileged:stable-alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY security-headers.conf /etc/nginx/snippets/security-headers.conf
EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]
