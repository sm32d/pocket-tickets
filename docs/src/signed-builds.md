# Signed Android builds

Use the **AAB** for Google Play and the **APK** for GitHub downloads or a
direct install. Build both from one commit, either on GitHub or locally.

## Release from a Git tag

1. Update the version and release notes, including the download links, Settings
   version, changelog and Play notes. Commit the changes on `main`. Check that
   the commit includes `.github/workflows/release.yml`.
2. After approval to publish, push the commit and a new annotated version tag.
   The example reads the version from `pubspec.yaml`. Run it once per release.

```powershell
if ((git branch --show-current) -ne 'main' -or (git status --porcelain)) {
    throw 'Start on main with a clean working tree.'
}
$version = (Select-String '^version: (\d+\.\d+\.\d+)\+\d+$' pubspec.yaml).Matches[0].Groups[1].Value
git tag -a "v$version" -m "Pocket Tickets $version" &&
    git push --atomic origin main "refs/tags/v$version"
```

3. Open [Flutter CI and Android release](https://github.com/sm32d/pocket-tickets/actions/workflows/release.yml).
   The workflow accepts tags such as `v0.6.2`. It checks that the commit is
   on `main`, the tag matches the app version, dependencies resolve from the
   lockfile, and formatting, analysis and tests pass.
4. Review the tagged code, including the workflow and build scripts, before
   approving **android-release** under **Review deployments**. Approved code
   has access to the signing files. Reject an unexpected tag or commit.
5. The approved job signs both builds and verifies their certificates. It
   publishes the APK with generated notes on the [Releases page](https://github.com/sm32d/pocket-tickets/releases).
   Compare the downloaded files with the SHA-256 hashes in the run summary.
6. Under **Artifacts** on the run summary, download the bundle ZIP within
   **seven days**. Extract the AAB and upload it to the intended Play Console
   track yourself. Anyone signed in with read access to this public repository
   can [download the artifact](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts).
   For a private bundle, use the local build steps below and avoid pushing a
   release tag.

Branch pushes and pull requests run checks only. When pushing a branch and
tag together, open the tag run for approval. Existing `v*` tags cannot be
moved or deleted. New releases are immutable once published. Use a new
version and tag to correct a published APK. If publication fails, check
for a draft before retrying.

### Signing environment

In **Settings → Environments → android-release**, allow only tags matching
`v*.*.*`, require review by `sm32d` and disable administrator bypass. Allow
self-review so the maintainer can approve their own tag. Maintain these
[environment secrets](https://docs.github.com/en/actions/concepts/security/secrets)
from the existing release credentials.

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Original keystore bytes encoded as a single Base64 line |
| `ANDROID_STORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Existing signing alias |
| `ANDROID_KEY_PASSWORD` | Password for that key |

The workflow checks the public certificate fingerprint against the previous
GitHub APK. Investigate any mismatch before changing the expected value.
Do not upload signing files as artifacts or include credentials in logs.

## Build locally

Run the commands below in PowerShell 7 from the repository root. Start with
the [development requirements](development.md#requirements). You also need
the JDK tools `jarsigner` and `keytool`, and Android SDK Build Tools.

If you have multiple Android SDKs, select the one with Command-line Tools
and Build Tools **before running Flutter**. On the Windows release machine
these commands select the Scoop installation for this PowerShell session.
On other machines, substitute your SDK directory.

```powershell
$env:ANDROID_HOME = "$HOME/scoop/apps/android-clt/current"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
flutter doctor -v
Test-Path "$env:ANDROID_HOME/cmdline-tools/latest/bin/apkanalyzer.bat"
```

Check the SDK path in the doctor output and look for `True`. If Flutter
reports that it failed to strip debug symbols, rerun the bundle build with
`-v`. A missing `cmdline-tools` message means Flutter could not inspect
the bundle. Correct the SDK selection and rebuild before distributing it.

## 1. Check signing before you build

For an existing release, use the original keystore and alias. If this machine
already has the correct signing setup, leave it intact. On a new machine,
restore the keystore from a secure backup outside the repository and restore
`android/key.properties` privately.

The file needs four entries, one per line. Replace these placeholders locally.
Use an absolute path with forward slashes on Windows.

```properties
storeFile=C:/private/path/to/upload.jks
storePassword=<keystore password>
keyAlias=<existing alias>
keyPassword=<key password>
```

Keep the keystore, properties file and passwords out of Git, terminal logs
and release uploads. Only people starting a **separate app** should follow
[Flutter's instructions for creating a new upload key](https://docs.flutter.dev/deployment/android#sign-the-app).

**Stop if the file is missing.** This project's Gradle configuration falls
back to the debug key even when you pass `--release`.

```powershell
if (!(Test-Path android/key.properties -PathType Leaf)) {
    throw 'Restore the signing properties before building.'
}
git check-ignore android/key.properties
```

The last command should print only the ignored file path.

## 2. Set the version and run checks

For a new release, set the approved version in `pubspec.yaml` and match
`appVersion` in `lib/screens/settings_screen.dart`. For example, `0.6.1+7`
displays as `0.6.1` and uses Android version code `7`. Increase the code
for every Play upload. When rebuilding a tag, keep its version unchanged.

```powershell
flutter pub get &&
    dart format --set-exit-if-changed lib test &&
    flutter analyze --no-pub &&
    flutter test --no-pub
git status --short
```

Resolve any failures and review unexpected changes before continuing.

## 3. Build both files

```powershell
flutter build appbundle --release --no-pub &&
    flutter build apk --release --no-pub
if ($LASTEXITCODE -ne 0) { throw 'Build failed. Do not use old outputs.' }

$aab = 'build/app/outputs/bundle/release/app-release.aab'
$apk = 'build/app/outputs/flutter-apk/app-release.apk'
Get-Item $aab, $apk | Select-Object Name, Length, LastWriteTime
```

Check that both timestamps match this build. Gradle signs both files during
the build. No separate signing step is needed.

## 4. Verify the signatures and version

Set `$tools` to the installed Build Tools directory. For a different SDK
location, find the Android SDK path with `flutter doctor -v`.

```powershell
$tools = "$env:ANDROID_HOME/build-tools/36.0.0"
& "$tools/apksigner.bat" verify --print-certs $apk
if ($LASTEXITCODE -ne 0) { throw 'APK verification failed' }
& "$tools/aapt.exe" dump badging $apk | Select-String '^package:'
jarsigner -verify $aab
keytool -printcert -jarfile $aab | Select-String 'SHA256:'
Get-FileHash $apk, $aab -Algorithm SHA256
```

- Check the package is `uk.sume.pockettickets` with the expected version name and code.
- Require `jar verified.` for the AAB. Stop for an unsigned bundle, a failed
  signature or unsigned payload entries. A self-signed certificate can give a
  trust-chain warning, so check its identity separately.
- Compare the APK signer's certificate SHA-256 with a trusted previous GitHub
  APK using the same `apksigner` command. Compare the AAB certificate SHA-256
  with the upload certificate in Play Console. Ignore case and colons. This
  project signs both outputs with the same key. Play may use a separate app
  signing key for installs. The file hashes identify individual downloads and
  change with each build.

See Android's [APK verification](https://developer.android.com/tools/apksigner)
and [bundle signing](https://developer.android.com/build/building-cmdline#sign_cmdline)
references.

## 5. Test and distribute

With one authorised Android device connected, test the APK over the previous
direct install. Open a sample ticket and go back. Check the version in Settings.

```powershell
adb devices
adb install -r $apk
```

If Android reports a signature mismatch, check the installation source and
certificate before proceeding. Uninstalling can erase local data.

For an automated GitHub release, follow the tag steps above. For Play, select the
intended track and upload the verified AAB with the notes in
`store-assets/play/whats-new.txt`. Keep copies of the outputs and checksums
in a safe location before running `flutter clean`, which removes `build/`.
