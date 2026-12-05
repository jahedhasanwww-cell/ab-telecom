#!/usr/bin/env bash
set -e
[ -f backend/.env ] || cp backend/.env.example backend/.env
docker-compose up --build -d
echo "Backend API: http://localhost:3000/api/v1/health/readiness"
echo "Admin Web  : http://localhost:8080"
