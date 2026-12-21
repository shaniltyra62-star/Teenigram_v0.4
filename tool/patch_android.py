"""Adds what a freshly generated Flutter Android project is missing for Teenigram:
internet permission (release builds have none) and the Google-login deep link."""
import re, sys
p = 'android/app/src/main/AndroidManifest.xml'
s = open(p, encoding='utf-8').read()
if 'io.teenigram.app' in s:
    sys.exit(0)
perm = '    <uses-permission android:name="android.permission.INTERNET"/>\n'
link = '''            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="io.teenigram.app" android:host="login-callback"/>
            </intent-filter>
'''
if 'android.permission.INTERNET' not in s:
    s = s.replace('<application', perm + '    <application', 1)
s = s.replace('</activity>', link + '        </activity>', 1)
app = re.sub(r'android:label="[^"]*"', 'android:label="Teenigram"', s, count=1)
open(p, 'w', encoding='utf-8').write(app)
print('patched', p)
