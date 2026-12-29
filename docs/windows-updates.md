# Windows updates

Windows builds of StreamKit Chat Reader with an update key check `streamkit-config/public/app.json` at launch. Twitch and YouTube share this feed. Users can also check manually in Settings → General → Updates. Both checks announce new versions on the home screen. Chat Reader waits for the user to click Download, then installs the verified update when the app closes.

[Available](../screenshots/updates/available.png) · [Downloading](../screenshots/updates/downloading.png) · [Ready](../screenshots/updates/ready.png) · [Restart](../screenshots/updates/restart.png) · [Retry](../screenshots/updates/retry.png) · [Beta](../screenshots/updates/beta.png) · [Switch](../screenshots/updates/switch.png) · [Stable](../screenshots/updates/stable.png)

## One-time setup

Create one Ed25519 key pair for the project. Back up the private key securely outside the checkout. Installed clients keep the public key they shipped with, so replacing the key without a transition release would disable automatic updates for them.

The following command runs in a private directory outside the repository. It refuses to overwrite an existing key and prints only the public value.

```sh
node -e "const c=require('node:crypto'), k=c.generateKeyPairSync('ed25519'); require('node:fs').writeFileSync('streamkit.pem',k.privateKey.export({format:'pem',type:'pkcs8'}),{flag:'wx',mode:0o600}); console.log(Buffer.from(k.publicKey.export({format:'jwk'}).x,'base64url').toString('base64'))"
```

Configure the following GitHub Actions values in **mentegago/streamkit**.

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `STREAMKIT_UPDATE_KEY` | The printed base64 public key |
| Secret | `STREAMKIT_SIGNING_KEY` | Entire contents of streamkit.pem, including the header and footer |
| Secret | `STREAMKIT_CONFIG_TOKEN` | Fine-grained token restricted to mentegago/streamkit-config with read/write access to Contents and Pull requests |

Only use the signing secret in trusted release workflows. The build embeds the public key. The signing step checks that the two keys match. A missing or mismatched key prevents draft publication. Builds without a public key disable updates. Builds with the public key but no installed helper can open a verified download link manually.

Deploy `public/app.json` in the config repository before the first release. Set `windows.release` to `null` until the first signed release PR lands. Keep announcements alongside `release` so they can be edited independently.

## Shipping a release

1. Increase `appBuildNumber` in `lib/app_version.dart` and the number after `+` in `pubspec.yaml`. The updater compares that number with `latestBuildNumber`. The visible version and release tag come from `appDisplayVersion`. Multiple test builds can share that version until the tag is published.
2. Run **Build Windows Installer** with the release option. Review the draft installer and `streamkit-update.json`. Publish the draft as a stable release when ready.
3. **Publish StreamKit update** fetches both public assets, verifies the signature and opens a PR against `streamkit-config/master`. Review and merge it to deploy via the existing Pages workflow. The PR replaces only `windows.release`.
4. To retry a failed sync, run **Publish StreamKit update** with the published tag. Drafts, prereleases, older builds and conflicting builds are rejected. Check the build number again before merging a pending PR.

## Update behavior

Chat Reader reads the installer URL (`downloadUrl`), byte count (`fileSize`) and checksum (`sha256`) from `windows.release`. The signature covers these fields, the build number and the version. This signature is separate from Windows Authenticode. Windows may prompt for elevation on all-users installs.

The release workflow defaults to GitHub hosting. To use another host, set the optional Actions variable `STREAMKIT_DOWNLOAD_URL` to the full HTTPS URL before signing and make the same installer available there before publishing. Changing the URL or checksum requires signing the metadata again. The app never queries the GitHub Releases API.

After download, Chat Reader checks the size and SHA-256 on disk. It passes the signed expectations to the installed helper when exiting. The helper waits for the app to close, then locks and rechecks the installer before starting Inno Setup. **Restart now** also reopens Chat Reader. A failed final check or cancelled elevation leaves a retry marker for the next launch. A beta user must explicitly choose the stable version and can cancel before exiting.

## Local verification

Run `./tool/check.ps1` after `flutter pub get`. After a Windows release build run `./tool/test-helper.ps1` in PowerShell with Inno Setup 6 installed. The helper test builds a disposable per-user fixture and verifies both the original and a modified copy. Pass `-Compiler` to specify a different ISCC.exe path.
