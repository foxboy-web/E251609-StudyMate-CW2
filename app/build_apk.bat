@echo off
cd /d "%~dp0"
call flutter pub get
if errorlevel 1 exit /b 1
call flutter analyze
if errorlevel 1 exit /b 1
call flutter test
if errorlevel 1 exit /b 1
call flutter build apk --release
if errorlevel 1 exit /b 1
echo APK: %CD%\build\app\outputs\flutter-apk\app-release.apk
