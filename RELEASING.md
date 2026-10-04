# Releasing Forma to the Play Store

This document describes how to cut a release and what one-time setup is required.

## How releases work

1. **PR merge → release PR** — every commit squashed onto `main` is read by
   `release-please`. When there are releasable changes it opens (or updates) a
   release PR that bumps `pubspec.yaml`, regenerates `CHANGELOG.md`, and
   proposes a new version tag.
2. **Release PR merge → tag + GitHub Release** — merging the release PR causes
   `release-please` to push a `vMAJOR.MINOR.PATCH` tag and create a GitHub
   Release with the changelog body.
3. **Tag push → Play Store upload** — the `release.yml` workflow triggers on
   the new tag, builds a signed AAB + APK, attaches both to the GitHub Release,
   and uploads the AAB to the Play Console **internal testing** track as a
   draft. Production promotion is a manual Play Console click.

Pre-release tags (`v*-rc*`, `v*-beta*`) build and attach artifacts but skip
the Play Console upload.

---

## One-time secrets setup

All secrets live in **GitHub → Settings → Secrets and variables → Actions**.

### `RELEASE_PLEASE_TOKEN`

A GitHub **Personal Access Token (classic)** with:
- `repo` scope (or at minimum `contents: write` + `pull-requests: write`)

**Why a PAT?** Tags created by the built-in `GITHUB_TOKEN` do not re-trigger
other Actions workflows. A PAT is required so the tag pushed by release-please
fires the `release.yml` workflow.

### Android signing keystore

You need a Play Store **upload keystore** (distinct from the app-signing key
managed by Google). If you don't have one yet:

```sh
keytool -genkey -v \
  -keystore upload-key.keystore \
  -alias upload \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000
```

Then add these four secrets:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -i upload-key.keystore` (one line) |
| `KEY_ALIAS` | The alias you chose (e.g. `upload`) |
| `KEY_PASSWORD` | Key password |
| `STORE_PASSWORD` | Keystore password |

### `PLAY_SUPPLY_JSON_KEY`

A Google Cloud **service account** JSON key with the **Release Manager** role
on your Play Console app.

1. Go to [Google Play Console → Setup → API access](https://play.google.com/console/developers/api-access).
2. Link to a Google Cloud project and create a service account.
3. Grant the service account **Release Manager** permissions on the app.
4. Download the JSON key.
5. Paste the entire JSON (single line or pretty-printed) as the secret value.

### GitHub Environment: `production`

The `release.yml` job runs under the `production` environment. Create it at
**GitHub → Settings → Environments → New environment** (name: `production`).
You can optionally add required reviewers for an extra approval gate before
Play Store upload.

---

## Local release signing (optional)

To run `flutter build appbundle --release` locally with a real keystore:

```sh
cp android/key.properties.example android/key.properties
# Edit android/key.properties with your actual values
```

`android/key.properties` is gitignored and will never be committed.
