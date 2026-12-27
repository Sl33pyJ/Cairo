# Release checklist

1. Run `swift test -c release` and `./build.sh` on macOS.
2. Verify `codesign --verify --deep --strict dist/Cairo.app`.
3. Review the clean export for personal data, credentials, artwork rights and third-party license obligations.
4. Test navigation, accessibility, glass settings and local playback on a real Mac and display.
5. For a public distribution, use a Developer ID certificate and notarize the app. Ad hoc signatures do not establish developer identity.
6. Archive the app with `ditto -c -k --sequesterRsrc --keepParent dist/Cairo.app Cairo-macOS-arm64.zip` and publish a SHA-256 checksum.
