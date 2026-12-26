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

1. **Bug reporting.** Verify that Report a problem opens the Plebeian GitHub
   bug form on the release channel, pre-fills the version, and lets a tester
   attach reviewed diagnostics. Confirm a maintainer receives a test report.
   Keep this open until the full reporting path is verified.

3. **No dependence on upstream-owned accounts or hosts for distribution.**
   Verify owner control of signing credentials and publisher identities for
   each channel in use. Sweep for other references with `git grep -n "edde746"`.
   Build-time dependencies on upstream libraries (mpv-build, mpv-android,
   libdovi-builds) are fine. Anything that identifies the publisher, receives
   user data, or serves update and release metadata must not use upstream accounts.
   Keep the attribution in rule 5.

4. **Privacy policy matches the shipping app.** Check the final build against
   `PRIVACY.md`, including the optional GitHub report flow. Re-check it whenever
   a feature that sends data is added or removed, including custom builds with
   a crash-reporting destination.

5. **GPL-3.0 compliance.** Keep the attribution to Plezy by edde746 (README and
   in-app About/licenses), keep `LICENSE`, and make sure the source for every
   published build is publicly available at its release tag. Never remove the
   upstream attribution.

6. **No upstream branding.** Store listings, icons, screenshots, bundle and
   package IDs, and user-facing strings must say Plebeian, not Plezy, and must
   not use upstream accounts. Check with `git grep -n -i "plezy"`. The
   attribution in rule 5 is the exception.
