#!/bin/sh
# Builds out/Dayglim-Setup.exe. Works on Linux, macOS and Windows with .NET 10 and NSIS.
set -e
cd "$(dirname "$0")"
version=$(sed -n 's|.*<Version>\(.*\)</Version>.*|\1|p' Directory.Build.props)
rm -rf out/app
dotnet publish src/Dayglim -c Release -r win-x64 -o out/app
makensis -V2 -INPUTCHARSET UTF8 "-DVERSION=$version" "-DFILES=$PWD/out/app" "-DOUT=$PWD/out/Dayglim-Setup.exe" installer/Dayglim.nsi
ls -l out/Dayglim-Setup.exe
