FROM ghcr.io/cirruslabs/flutter:stable AS builder
ARG API_BASE_URL=http://localhost:3000/api/v1
WORKDIR /app
COPY . .
RUN flutter create . --platforms=web && flutter pub get && flutter build web --release --dart-define=API_BASE_URL=${API_BASE_URL}

FROM nginx:1.27-alpine
COPY --from=builder /app/build/web /usr/share/nginx/html
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
