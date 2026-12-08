@echo off
REM Runs Alkan in Chrome (no Android Studio needed). Needs Flutter on PATH.
call flutter pub get
call dart run sqflite_common_ffi_web:setup
call flutter run -d chrome
