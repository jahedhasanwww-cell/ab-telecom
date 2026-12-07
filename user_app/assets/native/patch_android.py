import glob, os, re, shutil, sys

app_label = sys.argv[1]
default_pkg = sys.argv[2]

manifest_path = 'android/app/src/main/AndroidManifest.xml'
s = open(manifest_path, encoding='utf-8').read()

# Set app label
s = re.sub(r'android:label="[^"]*"', f'android:label="{app_label}"', s, count=1)

# Add required permissions for Offline Notifications, Camera, and In-App Direct APK Install
perms = [
    'android.permission.INTERNET',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.VIBRATE',
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.FOREGROUND_SERVICE_DATA_SYNC',
    'android.permission.CAMERA',
    'android.permission.REQUEST_INSTALL_PACKAGES',
    'android.permission.USE_BIOMETRIC',
]
ins_perms = ''.join(f'    <uses-permission android:name="{pm}"/>\n' for pm in perms if pm not in s)
if ins_perms:
    s = s.replace('<application', ins_perms + '    <application', 1)

# Register AlertSyncService and FileProvider inside <application>
svc_tag = (
    '\n        <service\n'
    '            android:name=".AlertSyncService"\n'
    '            android:enabled="true"\n'
    '            android:exported="false"\n'
    '            android:foregroundServiceType="dataSync"/>\n'
)
if 'AlertSyncService' not in s:
    s = s.replace('</application>', svc_tag + '    </application>', 1)

provider_tag = (
    '\n        <provider\n'
    '            android:name="androidx.core.content.FileProvider"\n'
    '            android:authorities="${applicationId}.fileprovider"\n'
    '            android:exported="false"\n'
    '            android:grantUriPermissions="true">\n'
    '            <meta-data\n'
    '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
    '                android:resource="@xml/file_paths"/>\n'
    '        </provider>\n'
)
if 'androidx.core.content.FileProvider' not in s:
    s = s.replace('</application>', provider_tag + '    </application>', 1)

open(manifest_path, 'w', encoding='utf-8').write(s)

# Create res/xml/file_paths.xml for FileProvider
xml_dir = 'android/app/src/main/res/xml'
os.makedirs(xml_dir, exist_ok=True)
open(os.path.join(xml_dir, 'file_paths.xml'), 'w', encoding='utf-8').write(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<paths>\n'
    '    <cache-path name="updates" path="updates/"/>\n'
    '</paths>\n'
)

# Patch Kotlin MainActivity.kt and write AlertSyncService.kt
kt_files = glob.glob('android/app/src/main/kotlin/**/MainActivity.kt', recursive=True)
main_tmpl = open('assets/native/MainActivity.kt.tmpl', encoding='utf-8').read()
svc_tmpl = open('assets/native/AlertSyncService.kt.tmpl', encoding='utf-8').read()
for kf in kt_files:
    orig = open(kf, encoding='utf-8').read()
    m = re.search(r'package\s+([\w.]+)', orig)
    pkg = m.group(1) if m else default_pkg
    open(kf, 'w', encoding='utf-8').write(main_tmpl.replace('__PACKAGE_NAME__', pkg))
    svc_path = os.path.join(os.path.dirname(kf), 'AlertSyncService.kt')
    open(svc_path, 'w', encoding='utf-8').write(svc_tmpl.replace('__PACKAGE_NAME__', pkg))
    print('Patched Kotlin files in:', os.path.dirname(kf), 'pkg:', pkg)

# Copy mipmap & status-bar drawable icons
for src_dir in glob.glob('assets/icons/android/*'):
    if os.path.isdir(src_dir):
        dst_dir = os.path.join('android/app/src/main/res', os.path.basename(src_dir))
        os.makedirs(dst_dir, exist_ok=True)
        for fn in os.listdir(src_dir):
            shutil.copy2(os.path.join(src_dir, fn), os.path.join(dst_dir, fn))

# Persistent Release Signing via GitHub Secrets
if os.path.exists('android/key.properties'):
    kts = 'android/app/build.gradle.kts'
    grv = 'android/app/build.gradle'
    if os.path.exists(kts):
        g = open(kts, encoding='utf-8').read()
        if 'signingConfigs' not in g:
            header = (
                'import java.util.Properties\n'
                'import java.io.FileInputStream\n'
                'val keystoreProperties = Properties()\n'
                'val keystorePropertiesFile = rootProject.file("key.properties")\n'
                'if (keystorePropertiesFile.exists()) {\n'
                '    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n'
                '}\n\n'
            )
            sig_block = (
                '    signingConfigs {\n'
                '        create("release") {\n'
                '            keyAlias = keystoreProperties.getProperty("keyAlias")\n'
                '            keyPassword = keystoreProperties.getProperty("keyPassword")\n'
                '            storeFile = file(keystoreProperties.getProperty("storeFile"))\n'
                '            storePassword = keystoreProperties.getProperty("storePassword")\n'
                '        }\n'
                '    }\n'
                '    buildTypes {'
            )
            g = header + g.replace('    buildTypes {', sig_block, 1)
            g = g.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')
            open(kts, 'w', encoding='utf-8').write(g)
            print('Configured persistent release signing in build.gradle.kts')
    elif os.path.exists(grv):
        g = open(grv, encoding='utf-8').read()
        if 'signingConfigs' not in g:
            header = (
                'def keystoreProperties = new Properties()\n'
                'def keystorePropertiesFile = rootProject.file("key.properties")\n'
                'if (keystorePropertiesFile.exists()) {\n'
                '    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n'
                '}\n\n'
            )
            sig_block = (
                '    signingConfigs {\n'
                '        release {\n'
                '            keyAlias keystoreProperties["keyAlias"]\n'
                '            keyPassword keystoreProperties["keyPassword"]\n'
                '            storeFile file(keystoreProperties["storeFile"])\n'
                '            storePassword keystoreProperties["storePassword"]\n'
                '        }\n'
                '    }\n'
                '    buildTypes {'
            )
            g = header + g.replace('    buildTypes {', sig_block, 1)
            g = g.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.release')
            open(grv, 'w', encoding='utf-8').write(g)
            print('Configured persistent release signing in build.gradle')
