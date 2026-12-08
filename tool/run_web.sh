#!/usr/bin/env sh
# Runs Alkan in Chrome (no Android Studio needed). Needs Flutter on PATH.
flutter pub get && dart run sqflite_common_ffi_web:setup && flutter run -d chrome
