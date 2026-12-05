@echo off
echo ====================================================
echo   AB Telecom — User & Admin Release APK Builder
echo ====================================================
set /p API_URL="Enter Backend API URL (press Enter for default http://10.0.2.2:3000/api/v1): "
if "%API_URL%"=="" set API_URL=http://10.0.2.2:3000/api/v1

echo.
echo [1/2] Building AB Telecom User APK...
cd user_app
call flutter create . --platforms=android
call flutter pub get
call flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=API_BASE_URL=%API_URL%
cd ..

echo.
echo [2/2] Building AB Telecom Admin APK...
cd admin_app
call flutter create . --platforms=android
call flutter pub get
call flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=API_BASE_URL=%API_URL%
cd ..

echo.
echo DONE! Your APKs are ready:
echo - user_app\build\app\outputs\flutter-apk\app-release.apk
echo - admin_app\build\app\outputs\flutter-apk\app-release.apk
pause
