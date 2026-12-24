#!/bin/sh
# Builds out/DailyOS-Setup.exe. Works on Linux, macOS and Windows with .NET 10 and NSIS.
set -e
cd "$(dirname "$0")"
version=$(sed -n 's|.*<Version>\(.*\)</Version>.*|\1|p' Directory.Build.props)
rm -rf out/app
dotnet publish src/DailyOS -c Release -r win-x64 -o out/app
makensis -V2 -INPUTCHARSET UTF8 "-DVERSION=$version" "-DFILES=$PWD/out/app" "-DOUT=$PWD/out/DailyOS-Setup.exe" installer/DailyOS.nsi
ls -l out/DailyOS-Setup.exe
