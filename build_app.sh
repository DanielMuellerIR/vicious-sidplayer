#!/bin/bash
set -euo pipefail

echo "=== Building Vicious SID Player App in Release Mode ==="
swift build -c release
binary_directory="$(swift build -c release --show-bin-path)"
APP_VERSION="$(cat VERSION)"
SPARKLE_PUBLIC_KEY="$(cat config/sparkle-public-key.txt)"

echo "=== Creating macOS App Bundle structure ==="
APP_DIR="Vicious SID Player.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
APPLE_TEAM_ID="${APPLE_TEAM_ID:-9QSWKSR4NQ}"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:-Developer ID Application: Daniel Mueller ($APPLE_TEAM_ID)}"
SIGN_APP="${SIGN_APP:-auto}"

# Recreate the folders
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy release binary
cp "$binary_directory/ViciousSIDPlayerApp" "$MACOS_DIR/"
CORE_RESOURCES="$binary_directory/ViciousSIDPlayer_ViciousSIDPlayerCore.bundle"
ditto "$CORE_RESOURCES" "$RESOURCES_DIR/${CORE_RESOURCES##*/}"

# Beide Apps verwenden denselben Schlüssel für den Dokumenttyp und die UTI.
for language in de en; do
    mkdir -p "$RESOURCES_DIR/$language.lproj"
    cp "ios/ViciousSIDPlayer/$language.lproj/InfoPlist.strings" "$RESOURCES_DIR/$language.lproj/"
done

echo "=== Embedding Sparkle ==="
SPARKLE_SOURCE="$(find .build/artifacts/sparkle -type d -name Sparkle.framework -print -quit)"
SPARKLE_LICENSE="$(find .build/artifacts/sparkle -type f -name LICENSE -print -quit)"
if [[ -z "$SPARKLE_SOURCE" || -z "$SPARKLE_LICENSE" ]]; then
    echo "ABBRUCH: Sparkle-Framework oder Lizenz fehlt nach dem Build." >&2
    exit 1
fi
SPARKLE_FRAMEWORK="$CONTENTS_DIR/Frameworks/Sparkle.framework"
mkdir -p "$CONTENTS_DIR/Frameworks"
ditto "$SPARKLE_SOURCE" "$SPARKLE_FRAMEWORK"
# Die Haupt-App ist nicht sandboxed; nur ihre Quick-Look-Extension ist es.
rm -rf "$SPARKLE_FRAMEWORK/Versions/B/XPCServices" "$SPARKLE_FRAMEWORK/XPCServices"
cp "$SPARKLE_LICENSE" "$RESOURCES_DIR/Sparkle-LICENSE.txt"
install -m 0644 LICENSE "$RESOURCES_DIR/LICENSE"
cmp LICENSE "$RESOURCES_DIR/LICENSE"

echo "=== Assembling Quick Look extension (.appex) ==="
# Die Quick-Look-Preview-Extension spielt .sid-Dateien direkt im Finder ab
# (Leertaste). Sie lebt als eigenes Mini-Bundle unter Contents/PlugIns/ und
# wird vom System ueber die NSExtension-Keys in ihrer Info.plist gefunden.
APPEX_DIR="$CONTENTS_DIR/PlugIns/ViciousSIDQuickLook.appex"
APPEX_CONTENTS="$APPEX_DIR/Contents"
mkdir -p "$APPEX_CONTENTS/MacOS"
cp "$binary_directory/ViciousSIDQuickLook" "$APPEX_CONTENTS/MacOS/"
mkdir -p "$APPEX_CONTENTS/Resources"
ditto "$CORE_RESOURCES" "$APPEX_CONTENTS/Resources/${CORE_RESOURCES##*/}"

cat <<EOF > "$APPEX_CONTENTS/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>de</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>ViciousSIDQuickLook</string>
    <key>CFBundleIdentifier</key>
    <string>com.viben.ViciousSIDPlayer.QuickLook</string>
    <key>CFBundleName</key>
    <string>SID Quick Look</string>
    <key>CFBundleDisplayName</key>
    <string>Vicious SID Quick Look</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>$APP_VERSION</string>
    <key>CFBundleVersion</key>
    <string>$APP_VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.quicklook.preview</string>
        <key>NSExtensionPrincipalClass</key>
        <string>PreviewViewController</string>
        <key>NSExtensionAttributes</key>
        <dict>
            <key>QLSupportedContentTypes</key>
            <array>
                <string>com.viben.sid-tune</string>
                <string>org.sidmusic.sidtune</string>
            </array>
            <key>QLSupportsSearchableItems</key>
            <false/>
        </dict>
    </dict>
</dict>
</plist>
EOF

# App-Extensions MUESSEN sandboxed sein, sonst laedt das System sie nicht.
# Lesezugriff auf die previewte Datei gewaehrt Quick Look selbst.
QL_ENTITLEMENTS="$(mktemp -t ql-entitlements).plist"
cat <<EOF > "$QL_ENTITLEMENTS"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-only</key>
    <true/>
</dict>
</plist>
EOF

# Compile and copy AppIcon.icns if AppIcon.png exists
if [ -f "src/AppIcon.png" ]; then
    echo "=== Compiling AppIcon.icns ==="
    mkdir -p AppIcon.iconset
    sips -s format png -z 16 16     src/AppIcon.png --out AppIcon.iconset/icon_16x16.png
    sips -s format png -z 32 32     src/AppIcon.png --out AppIcon.iconset/icon_16x16@2x.png
    sips -s format png -z 32 32     src/AppIcon.png --out AppIcon.iconset/icon_32x32.png
    sips -s format png -z 64 64     src/AppIcon.png --out AppIcon.iconset/icon_32x32@2x.png
    sips -s format png -z 128 128   src/AppIcon.png --out AppIcon.iconset/icon_128x128.png
    sips -s format png -z 256 256   src/AppIcon.png --out AppIcon.iconset/icon_128x128@2x.png
    sips -s format png -z 256 256   src/AppIcon.png --out AppIcon.iconset/icon_256x256.png
    sips -s format png -z 512 512   src/AppIcon.png --out AppIcon.iconset/icon_256x256@2x.png
    sips -s format png -z 512 512   src/AppIcon.png --out AppIcon.iconset/icon_512x512.png
    sips -s format png -z 1024 1024 src/AppIcon.png --out AppIcon.iconset/icon_512x512@2x.png
    iconutil -c icns AppIcon.iconset
    cp AppIcon.icns "$RESOURCES_DIR/"
    rm -rf AppIcon.iconset AppIcon.icns
fi

# Create Info.plist
cat <<EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>de</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>ViciousSIDPlayerApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.viben.ViciousSIDPlayer</string>
    <key>CFBundleName</key>
    <string>Vicious SID Player</string>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 Daniel Müller</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$APP_VERSION</string>
    <key>CFBundleVersion</key>
    <string>$APP_VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>SUFeedURL</key>
    <string>https://danielmuellerir.github.io/vicious-sidplayer/appcast.xml</string>
    <key>SUPublicEDKey</key>
    <string>$SPARKLE_PUBLIC_KEY</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>
    <key>SUAutomaticallyUpdate</key>
    <false/>
    <key>SUAllowsAutomaticUpdates</key>
    <false/>
    <key>SUEnableSystemProfiling</key>
    <false/>
    <key>SUVerifyUpdateBeforeExtraction</key>
    <true/>
    <key>SURequireSignedFeed</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Commodore 64 SID Tune</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Owner</string>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>sid</string>
            </array>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.viben.sid-tune</string>
            </array>
            <key>CFBundleTypeIconFile</key>
            <string>AppIcon</string>
        </dict>
    </array>
    <!-- Fernsteuerung ueber ein URL-Schema: "open vicioussid://next" steuert die
         laufende App, ohne Netzwerkdienst und ohne offenen Port. Was das Schema
         darf (und was bewusst nicht), steht im Core in RemoteCommand.swift. -->
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>com.viben.ViciousSIDPlayer.remote</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>vicioussid</string>
            </array>
        </dict>
    </array>
    <!-- Eigener UTI fuer .sid: darueber findet Quick Look unsere Preview-
         Extension (QLSupportedContentTypes in der appex-Info.plist). -->
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>com.viben.sid-tune</string>
            <key>UTTypeDescription</key>
            <string>Commodore 64 SID Tune</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.data</string>
                <string>public.audio</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>sid</string>
                </array>
                <key>public.mime-type</key>
                <array>
                    <string>audio/prs.sid</string>
                </array>
            </dict>
        </dict>
    </array>
</dict>
</plist>
EOF

# Hardened Runtime ist Pflicht fuer spaetere Notarisierung.
# --timestamp kontaktiert Apples Zeitstempel-Server, der gelegentlich
# transient mit errSecInternalComponent abbricht -> bis zu 3 Versuche.
sign_with_retry() {
    local sign_attempt=0
    until codesign --force --options runtime --timestamp "$@"; do
        sign_attempt=$((sign_attempt + 1))
        if [[ "$sign_attempt" -ge 3 ]]; then
            echo "ABBRUCH: codesign nach 3 Versuchen fehlgeschlagen." >&2
            exit 1
        fi
        echo "codesign-Versuch $sign_attempt fehlgeschlagen (oft transienter Zeitstempel-Fehler) — neuer Versuch in 5s..." >&2
        sleep 5
    done
}

# Ad-hoc-Signatur ("--sign -"): keine Developer-ID, aber eine gueltige Signatur.
# Auch hier von innen nach aussen und die .appex MIT ihren Entitlements — ohne
# die laedt das System die sandboxed Extension nicht.
sign_adhoc() {
    sign_sparkle -
    codesign --force --options runtime --entitlements "$QL_ENTITLEMENTS" --sign - "$APPEX_DIR"
    # Ohne Team-ID würde Library Validation das ad hoc signierte Framework sperren.
    codesign --force --sign - "$APP_DIR"
}

sign_sparkle() {
    local identity="$1" target
    for target in \
        "$SPARKLE_FRAMEWORK/Versions/B/Autoupdate" \
        "$SPARKLE_FRAMEWORK/Versions/B/Updater.app" \
        "$SPARKLE_FRAMEWORK"
    do
        if [[ "$identity" == "-" ]]; then
            codesign --force --sign - "$target"
        else
            sign_with_retry --sign "$identity" "$target"
        fi
    done
}

# Strip verändert nur die App-Kopie, nachdem das dSYM gesichert wurde.
prepare_release_binary() {
    local binary="$1" source="$2" before after
    "$PWD/Tools/archive-dsym.sh" "$source" "$symbols_root"
    before="$(xcrun dwarfdump --uuid "$source" | awk '/^UUID: / { print $2, $3 }' | LC_ALL=C sort)"
    strip -S -x "$binary"
    after="$(xcrun dwarfdump --uuid "$binary" | awk '/^UUID: / { print $2, $3 }' | LC_ALL=C sort)"
    if [ "$before" != "$after" ]; then
        echo "Mach-O-UUID stimmt nicht mit dem Swift-Build überein: $binary" >&2
        exit 70
    fi
}

# Nur eigene Executables ändern; Sparkle wird unverändert übernommen.
symbols_root="$PWD/release-symbols/$APP_VERSION"
prepare_release_binary "$MACOS_DIR/ViciousSIDPlayerApp" "$binary_directory/ViciousSIDPlayerApp"
prepare_release_binary "$APPEX_DIR/Contents/MacOS/ViciousSIDQuickLook" "$binary_directory/ViciousSIDQuickLook"

echo "=== Checking code signing identity ==="
if [[ "$SIGN_APP" == "0" ]]; then
    # SIGN_APP=0 heisst "keine Developer-ID", NICHT "gar keine Signatur":
    # SwiftPM signiert nur die einzelnen Programme ad hoc. Ein App-BUNDLE
    # braucht zusaetzlich eine eigene Signatur mit Ressourcen-Siegel
    # (CodeResources) — ohne die meldet `codesign --verify` "code has no
    # resources but signature indicates they must be present". Und die sandboxed
    # Quick-Look-Extension bekommt ihre Entitlements ueberhaupt erst hier; ohne
    # sie lädt das System die Extension nicht.
    echo "SIGN_APP=0: Ad-hoc-Signatur (nur lokal lauffaehig, keine Notarisierung)."
    sign_adhoc
elif security find-identity -v -p codesigning | grep -Fq "$CODESIGN_IDENTITY"; then
    echo "=== Signing App Bundle ==="
    # Von innen nach außen: Sparkles Helfer und Framework, dann die .appex
    # mit Sandbox-Entitlements, zuletzt die App. --deep würde unter anderem
    # die Entitlements der Extension überschreiben.
    sign_sparkle "$CODESIGN_IDENTITY"
    sign_with_retry --entitlements "$QL_ENTITLEMENTS" --sign "$CODESIGN_IDENTITY" "$APPEX_DIR"
    sign_with_retry --sign "$CODESIGN_IDENTITY" "$APP_DIR"
    codesign --verify --deep --strict --verbose=2 "$APP_DIR"
elif [[ "$SIGN_APP" == "1" || "${REQUIRE_CODESIGN:-0}" == "1" ]]; then
    echo "ABBRUCH: Codesign-Identity nicht gefunden: $CODESIGN_IDENTITY" >&2
    echo "Tipp: SIGN_APP=0 bash build_app.sh baut lokal ohne Developer-ID." >&2
    exit 1
else
    echo "WARNUNG: Codesign-Identity nicht sichtbar. Ad-hoc-Signatur (nur lokal)."
    # Ad-hoc reicht lokal, damit das System die sandboxed .appex laedt;
    # fuer Releases weiterhin REQUIRE_CODESIGN=1 verwenden.
    sign_adhoc
fi
rm -f "$QL_ENTITLEMENTS"

echo "=== App Bundle Created Successfully: $APP_DIR ==="
echo "You can now double-click '$APP_DIR' in Finder to launch the player!"
# Maschinenlesbare Schlusszeile: Aufrufer (./build.sh, Agenten, CI) lesen den
# Ergebnispfad aus der letzten Zeile statt aus dem Log.
echo "BUILD OK: $PWD/$APP_DIR"
