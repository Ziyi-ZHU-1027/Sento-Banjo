#!/bin/bash
set -e

echo "Building..."
swift build -c release

echo "Packaging..."
mkdir -p Banjo.app/Contents/MacOS Banjo.app/Contents/Resources
mkdir -p Sento.app/Contents/MacOS Sento.app/Contents/Resources

cp .build/release/BanjoApp Banjo.app/Contents/MacOS/Banjo
cp .build/release/SentoApp Sento.app/Contents/MacOS/Sento
cp -r .build/release/DesktopPet_BanjoApp.bundle Banjo.app/Contents/Resources/
cp -r .build/release/DesktopPet_SentoApp.bundle Sento.app/Contents/Resources/

codesign --force --deep --sign - Banjo.app
codesign --force --deep --sign - Sento.app

echo "Done! Banjo.app and Sento.app are ready."
