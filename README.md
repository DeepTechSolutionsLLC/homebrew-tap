# DeepTech Solutions Homebrew Tap

This is the public Homebrew tap for DeepTech Solutions FZE LLC open-source projects.

## Install Deep Display

```sh
brew install --cask deeptechsolutionsllc/tap/deep-display
```

Alternative:

```sh
brew tap deeptechsolutionsllc/tap
brew install --cask deep-display
```

## Release Updates

Application repositories dispatch updates to this tap after they have built, signed, notarized, and uploaded public releases. Cask files are created automatically by dispatch events, so no manual initial `Casks/deep-display.rb` file is required.

Expected `repository_dispatch` payload fields:

- `app`
- `version`
- `build`
- `sha256`
- `url`

The app release workflow sends the complete release asset URL as `client_payload[url]`. This tap writes that URL directly into the cask after validation and does not reconstruct GitHub release URLs.

Example dispatch from an app repository:

```sh
RELEASE_ASSET_URL="https://github.com/DeepTechSolutionsLLC/deep-display/releases/download/${RELEASE_TAG}/Deep-Display-latest.dmg"

gh api repos/DeepTechSolutionsLLC/homebrew-tap/dispatches \
  -f event_type=update-cask \
  -f client_payload[app]=deep-display \
  -f client_payload[version]="${DEEPDISPLAY_MARKETING_VERSION}" \
  -f client_payload[build]="${DEEPDISPLAY_BUILD_VERSION}" \
  -f client_payload[sha256]="${cask_sha256}" \
  -f client_payload[url]="${RELEASE_ASSET_URL}"
```

App repositories should store `HOMEBREW_TAP_DISPATCH_TOKEN`. That token should be a fine-grained personal access token scoped to `DeepTechSolutionsLLC/homebrew-tap`.

Required token permissions:

- Contents: Read and write
- Metadata: Read

## Local Maintenance

Run the updater directly with:

```sh
ruby scripts/update_cask.rb <app> <version> <build> <sha256> <url>
```

Run tests with:

```sh
ruby test/update_cask_test.rb
```
