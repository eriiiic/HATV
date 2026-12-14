# Contributing to HASS TV Companion

Thanks for helping. Bug reports, fixes, new card support and polish for the 10-foot UI are all welcome.

## Reporting bugs

Open an [issue](https://github.com/eriiiic/HATV/issues) with:

- Your tvOS version, Apple TV model and Home Assistant version
- What you did, what you expected, and what happened
- For dashboard or card problems: the card's YAML and a screenshot. Feel free to rename entities first.

Never paste an access token, a full server URL you want to keep private, or camera images of your home.

## Making changes

1. Fork the repository and create a branch from `main`.
2. Follow the build steps in the [README](README.md#build-from-source). If you run on a real Apple TV, keep your Team, bundle ID and App Group changes out of your pull request.
3. Keep pull requests focused on one change, and describe how you tested it (Simulator or device, Sample Home or a real server).
4. Run the app and package tests before you open the pull request:

   ```bash
   xcodebuild test -project HATV.xcodeproj -scheme HATV \
     -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
     -only-testing:HATVTests CODE_SIGNING_ALLOWED=NO
   xcodebuild test -package-path Packages/HATVKit -scheme HATVKit-Package \
     -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
     CODE_SIGNING_ALLOWED=NO
   ```

## Code notes

- The project builds in Swift 6 language mode with strict concurrency. Models in `HATVModels` are `Sendable`.
- `MemberImportVisibility` is on: every Swift file must `import` each module whose members it uses, even if another file already imports it.
- Shared, UI-independent code goes in `Packages/HATVKit`. App screens live in `HATV/Features/<Feature>/`.
- Everything must work with the Siri Remote alone: check focus movement, focus effects and the Menu (back) button for any new screen.
- Don't add analytics, tracking or third-party services. The app only talks to the user's own Home Assistant server (plus optional anonymous radar tiles).

## Naming and trademarks

Please don't use the Home Assistant logo, or wording that suggests the app is official or certified ("Works with Home Assistant" is an official program). Refer to it as an independent client for Home Assistant.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
