#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build ../downloads
mcs -sdk:4.7.2 -target:winexe -platform:anycpu -optimize+ -win32icon:JieTu.ico \
  -r:System.Windows.Forms -r:System.Drawing -out:build/JieTu.exe Capture.cs Program.cs -resource:remove.ps1,remove.ps1
makensis -V3 setup.nsi
(cd ../downloads && shasum -a 256 JieTu-Windows-Setup.exe > JieTu-Windows-Setup.exe.sha256)
