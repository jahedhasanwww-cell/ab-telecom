@echo off
echo =============================================
echo   AB Telecom Backend + PostgreSQL Docker Launcher
echo =============================================
if not exist backend\.env (
  copy backend\.env.example backend\.env
)
docker-compose up --build -d
echo.
echo Backend API: http://localhost:3000/api/v1/health/readiness
echo Admin Web  : http://localhost:8080
pause
