# Agent rules for Plebeian

## Release blockers

Plebeian must not be published until every blocker below is resolved. "Published" means
any of these: pushing a release tag, creating a GitHub release, running
`scripts/release/deploy.py` or a fastlane lane, submitting to any app store, or
running the winget/package-update workflow.

If you are asked to do any of these, first check each blocker. If any is still
open, stop, list the open ones to the user, and do not publish. The user may
waive a blocker only explicitly, in chat, by naming it. When a blocker is
resolved, delete it from this list.

1. **Bug reporting.** A working way to learn about crashes and bugs must exist.
   That is either Sentry (a real `SENTRY_DSN` passed to release builds, with
   reports verified to arrive) or a replacement such as an in-app "Report a
   problem" that opens a pre-filled GitHub issue with logs attached. Until then:
   - Release builds pass `ENABLE_SENTRY=true`
     (`.github/workflows/build.yml`) but no DSN, so Sentry silently stays off.
   - The "Crash reporting" switch in Settings → Advanced does nothing.
   - The "Upload symbols to bugs.example.com" steps in `build.yml`, and
     `scripts/upload-symbols.*`, point at a placeholder host.

2. **No placeholder servers.** The Plebeian server URL defaults to
   `https://ice.example.com` (`lib/services/plebeian_server.dart`), so the
   features that use it fail: log upload (`logs_screen.dart`), Discord posters
   and the tracker OAuth proxy. Either host `server/` and set
   `PLEBEIAN_SERVER_URL` in release builds, or remove those features from the
   UI. Also remove the `example.com` entries in
   `android/app/src/main/res/xml/network_security_config.xml` and
   `lib/utils/certificate_trust.dart`. Check with:
   `git grep -n "example\.com" -- lib android ios macos windows linux .github scripts server`
   Hits in tests and doc comments are fine.

3. **Money goes to the right person.** Donations still point to the upstream
   author: `DonationService.donationUrl` (`liberapay.com/edde746`) and
   `.github/FUNDING.yml`, while release builds pass `ENABLE_DONATIONS=true`.
   Point them at the Plebeian owner's own account, or turn donations off.
   Supporter in-app purchases (`SUPPORTER_MODE=iap`) must use products in the
   owner's own App Store and Play accounts.

4. **No dependence on upstream-owned accounts or hosts for distribution.**
   - The Sparkle appcast `releaseNotesLink` uses `gh-html.edde746.dev`
     (`build.yml`).
   - The winget identifier is `edde746.Plebeian` (`update-packages.yml`,
     `README.md`). It must be a publisher ID the owner controls.
   - Sweep for others with `git grep -n "edde746"`. Build-time dependencies on
     upstream libraries (mpv-build, mpv-android, libdovi-builds) are fine.
     Anything that identifies the publisher, receives user data, or serves
     update and release metadata is not.

5. **Privacy policy matches the shipping app.**
   `website/src/routes/privacy/+page.svelte` must describe only what the
   release actually does. It currently lists removed integrations (Trakt,
   Simkl, MyAnimeList, AniList), Plebeian-hosted services that don't exist
   (crash reporting, log upload, sign-in handoff, Discord artwork), and a wrong
   canonical URL. Re-check it whenever a feature that sends data is added or
   removed.

6. **GPL-3.0 compliance.** Keep the attribution to Plezy by edde746 (README and
   in-app About/licenses), keep `LICENSE`, and make sure the source for every
   published build is publicly available at its release tag. Never remove the
   upstream attribution.

7. **No upstream branding.** Store listings, icons, screenshots, bundle and
   package IDs, and user-facing strings must say Plebeian, not Plezy, and must
   not use upstream accounts. Check with `git grep -n -i "plezy"`. The
   attribution in rule 6 is the exception.
