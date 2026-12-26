# Plebeian branding and customization audit

I compared Plebeian against `b3d4e66da`, the last commit before the initial rebranding, and inspected the current source, artwork, translations, packaging, and release configuration.

**The name change is thorough. The product identity still has considerable room to diverge.**

Only two tracked files contain the literal word `Plezy` — `README.md` and `AGENTS.md`. Both are appropriate references. However, I found several less obvious remnants that a simple search would miss.

## 1. Leftover upstream artifacts

These are the highest-priority findings.

| Artifact | Finding | Location |
|---|---|---|
| Windows installer | Identical installation GUID to Plezy. Potential installation and uninstall conflicts. | [build-installer.ps1:25](windows/build-installer.ps1#L25) |
| Windows Store | Upstream publisher name and certificate identity | [build-msix.ps1:47](windows/build-msix.ps1#L47) |
| Windows executable | `com.edde746` company name and upstream copyright | [Runner.rc:94](windows/runner/Runner.rc#L94) |
| Windows and macOS updates | Identical update-signing public key to Plezy | [Runner.rc:114](windows/runner/Runner.rc#L114), [Info.plist:57](macos/Runner/Info.plist#L57) |
| Apple signing | Original development team `G88U5B5783` | [iOS project](ios/Runner.xcodeproj/project.pbxproj#L542), [tvOS project](tvos/Runner.xcodeproj/project.pbxproj#L801) |
| Discord | Original application ID `1453773470306402439` | [discord_rpc_service.dart:56](lib/services/discord_rpc_service.dart#L56) |
| Donations | Still directs money to edde746 | [donation_service.dart](lib/services/donation_service.dart), [FUNDING.yml](.github/FUNDING.yml) |
| Linux packages | Upstream vendor and maintainer | [build-packages.py:18](linux/packaging/build-packages.py#L18) |
| Flatpak | Upstream developer name and ID | [metainfo.xml:8](linux/packaging/flatpak/io.github.seanocali.plebeian.metainfo.xml#L8) |
| macOS | Upstream product copyright | [AppInfo.xcconfig:6](macos/Runner/Configs/AppInfo.xcconfig#L6) |
| WinGet | `edde746.Plebeian` | [update-packages.yml:79](.github/workflows/update-packages.yml#L79) |
| Release notes | Hosted through `gh-html.edde746.dev` | [build.yml:1048](.github/workflows/build.yml#L1048) |
| Server | Upstream-owned bugs container image | [docker-compose.yml:26](server/docker-compose.yml#L26) |

The Windows installer GUID, update-signing keys, Apple development team and Discord application ID are particularly easy to overlook because they contain neither project's name.

I would give Plebeian its own identities for all four.

## 2. Artwork inconsistencies

Most of the replacement artwork looks consistent with your red-and-gold branding. I did find an older design still in use on Apple TV.

| Current Plebeian artwork | Remaining alternative artwork |
|---|---|
| ![Current Plebeian branding](android/app/src/main/res/drawable-xhdpi/tv_banner.png) | ![Old mint P artwork](tvos/Runner/Assets.xcassets/AppIcon.brandassets/Top%20Shelf%20Image.imageset/top-shelf.png) |

The mint-green **P** appears in both the tvOS App Store icon and standard Top Shelf image. It appears to originate from your initial rebranding work, rather than the original Plezy artwork.

Other findings:

- **iOS launch screen** references a missing `LaunchImage` asset in [LaunchScreen.storyboard](ios/Runner/Base.lproj/LaunchScreen.storyboard#L20).
- **Android launch screen** retains a plain dark background and Flutter template comments in [launch_background.xml](android/app/src/main/res/drawable/launch_background.xml).
- **Branded splash screens and wordmarks** exist under `assets/brand/` and `assets/splash/`, but I found no application code referencing them.
- **README section icons** are all unchanged from Plezy.
- **tvOS wide Top Shelf images** have dimensions inconsistent with the declared asset catalog size.

I'd finish consolidating the artwork before designing anything new.

## 3. Where Plebeian still resembles Plezy

I measured source-line similarity after normalizing the application name. This gives a useful indication of where inherited layouts remain, although it doesn't measure the final rendered appearance.

| Component | Similarity to Plezy |
|---|---:|
| Video controls framework | 99.9% |
| TV spotlight background | 99.7% |
| Sign-in screen | 99.5% |
| Playback timeline | 99.5% |
| Media cards | 99.3% |
| Desktop playback controls | 99.0% |
| TV browsing rail | 98.7% |
| Mobile playback controls | 98.6% |
| Media detail actions | 98.2% |
| Music Now Playing | 97.9% |
| Media detail screen | 96.9% |
| Explore | 96.8% |
| Downloads | 96.3% |
| Search | 95.5% |
| Libraries | 93.4% |
| Navigation rail | 81.4% |
| Settings | 80.0% |
| **Home / Discover** | **36.9%** |

Your recent home screen work has already made a substantial difference. I'd concentrate on the other frequently visited screens now.

## 4. Customizations I would prioritize

### A. Completely rethink onboarding

[auth_screen.dart](lib/screens/auth_screen.dart#L356)

The existing screen still follows Plezy's Plex-first design, with Jellyfin and Emby separated by an “or” divider.

I'd introduce:

- A prominent Plebeian wordmark.
- Three equally weighted provider choices.
- Nearby server discovery as a primary action.
- A separate connection screen for each provider.
- QR pairing as the default television experience.

This would establish Plebeian as an independent, multi-server media client from the first launch.

### B. Give media cards their own visual identity

[media_card.dart](lib/widgets/media_card.dart#L625) · [episode_card.dart](lib/widgets/episode_card.dart) · [hub_section.dart](lib/widgets/hub_section.dart)

These appear throughout the application, making them one of the highest-impact redesign opportunities.

I'd consider:

- A thin gold playback-progress indicator.
- A consistent red or gold keyboard/TV focus outline.
- Simplified watched indicators.
- Less artwork obscured by quality and status badges.
- Distinct landscape cards for Continue Watching.
- Cleaner typography beneath posters.
- More restrained hover and focus animations.

### C. Redesign the media detail screen

[media_detail_screen.dart](lib/screens/media_detail_screen.dart) · [action_buttons.dart](lib/screens/media_detail/action_buttons.dart)

This is probably the largest remaining opportunity to distinguish the browsing experience.

I'd explore a layout with:

- Poster and structured information side by side.
- A single prominent Play or Resume action.
- Secondary actions grouped into a compact toolbar.
- A restrained backdrop with less emphasis on gradients.
- A season selector integrated into the episode section.
- A dedicated technical information panel for codecs, HDR, audio and file versions.

### D. Develop a distinctive playback interface

[Desktop controls](lib/widgets/video_controls/desktop_video_controls.dart) · [Mobile controls](lib/widgets/video_controls/mobile_video_controls.dart) · [Timeline](lib/widgets/video_controls/widgets/timeline_slider.dart)

I'd preserve the underlying playback and input logic while redesigning the presentation.

- A compact bottom transport bar on desktop.
- A branded timeline with chapter divisions.
- A consolidated audio, subtitle and quality panel.
- Minimal controls during normal playback.
- A TV-specific layout emphasizing D-pad navigation.
- A consistent skip-intro and next-episode presentation.

### E. Build on your native design language work

[design_theme.dart](lib/theme/design_theme.dart) · [design_language.dart](lib/theme/design_language.dart)

Your Material, Cupertino, Fluent and automatic design language options are already a meaningful departure from Plezy.

I'd retain those and establish a small, consistent Plebeian identity across platforms.

| Element | Suggested treatment |
|---|---|
| Primary brand | Crimson `#FA0A2A` |
| Playback progress | Gold `#EDBB63` |
| Dark media background | `#110E14` |
| Settings | Native platform appearance |
| Artwork | Minimal decoration |
| Focus | High-contrast outline |
| Motion | Short, restrained transitions |

These colors come from your existing artwork. Native settings and branded media browsing could coexist quite naturally.

## 5. Obsolete features and customization remnants

See [P5 implementation](#p5-implementation) for the updated settings, playback
cleanup, problem reporting and Discord changes.

## 6. Documentation and wording

This is another surprisingly large area of similarity.

**1,957 of 1,975 current English translation strings are unchanged from Plezy after substituting the application name.**

The README also retains approximately 93% source-line similarity.

Specific issues include:

- The Apple, Amazon and Microsoft download badges still contain Plezy's original store identifiers.
- The downloads section describes an “upstream Plebeian app.”
- Homebrew, Arch, Fedora, Nix and other distribution instructions appear inherited and need verification.
- The obsolete group playback section was removed from the README.
- The in-app About and Licenses screens lack explicit Plezy attribution, which your repository rules require.

I'd rewrite the README around Plebeian's own product direction, screenshots, capabilities and installation methods. I'd also develop a consistent vocabulary for navigation, settings, playback prompts and error messages.

## 7. Upstream dependencies worth retaining

There are 54 tracked files containing `edde746`. Many are legitimate technical dependencies.

I'd leave these alone unless you specifically want complete infrastructure independence:

- `mpv-build`
- `mpv-android`
- `libdovi-builds`
- `libass`
- `media_controls`
- `background_downloader`

Replacing these solely for branding purposes would create substantial maintenance work with little visible benefit.

Keep the original copyright notices, GPL license and appropriate attribution as well.

---

## Recommended order of work

| Priority | Work |
|---|---|
| **P0** | Separate installer identities, signing keys, publisher accounts, donations and store links |
| **P1** | Finish platform artwork, splash screens, README and About screen |
| **P2** | Redesign onboarding, media cards and media details |
| **P3** | Redesign player controls and timeline |
| **P4** | Refine TV browsing, search, libraries and music |
| **P5** | Remove obsolete integrations, settings, translations and internal terminology |

My recommendation is to position Plebeian as a **native-feeling, independent, multi-server media client with a consistent cinematic identity**. Your recent home screen and platform design changes provide a good foundation for that direction.

The original audit covered source history and assets. It did not include app execution, external account ownership checks or release workflows.

## P2 implementation

- **Sign-in** gives Plex, Jellyfin and Emby equal space. Selecting Plex on TV starts QR pairing. Jellyfin and Emby show nearby servers before manual entry on phones and desktops. TV keeps the address field first for remote navigation.
- **Continue Watching** uses landscape artwork on home, TV and the expanded grid. Other rows retain their own artwork preferences. Cards use gold progress bars and red or gold keyboard focus outlines.
- **Media details** place posters beside the title when space and artwork permit. Play or Resume leads the action row. The season selector shares the episode heading on wider screens. Online titles with file details expose a File Info shortcut when space permits. The More menu provides access on TV and narrow screens.

Flutter widget tests cover these layouts, focus navigation and opening File Info. Live server pairing and physical TV checks remain unverified.

## P3 implementation

- **Playback controls** share a crimson Play/Pause action. Desktop groups the timeline and transport controls in a compact bottom bar. Phones hide previous and next buttons when both actions are unavailable. TV uses larger remote targets and a gold focus indicator.
- **Timeline** keeps the chapter gaps visible through both played and buffered portions. The gold rail thickens on focus, hover and drag. The chapter marker setting still controls the divisions. Live TV uses the same colors for its time-shift window.
- **Audio and subtitles** now includes the current playback quality and file version when the server allows switching. Select that row to open the existing picker. Playback Settings retains its shortcut.
- **Skip and Play Next** share crimson actions and visible countdowns. Skip Intro and Skip Credits show progress along the button edge.

Flutter tests cover chapter rendering, scrubbing, accessibility, remote focus, quality changes and countdowns. Playback against live servers and physical TV remotes remains unverified.

## P4 implementation

- **TV browsing** marks the active row and shows the selected item's position among the media cards loaded in that row. The counter follows D-pad movement and screen reader selection. Options and View All sit outside the count.
- **Search** shows match counts on category filters, including matches outside the first 100 ranked results. A single category gets a short heading with its displayed result count. Up from the first result still goes straight to the search field in that layout.
- **Library browsing** shows the matching item total, active filters and sort direction in the browse controls. Long filter names scroll horizontally on desktop and TV. Phones show the summary in Library Options. Restored calendar years display immediately. Other saved values with unknown names show a count until the server supplies labels.
- **Music** shows the current position in multi-track queues. Now Playing, the mini player, the queue and synced lyrics share Plebeian's playback colors. The full player distinguishes keyboard focus from the current playback state.

Flutter tests cover TV row numbering, keyboard navigation on narrow screens, search ranking and refinement, saved filters, sort changes and queue updates. Physical TV navigation and live server checks remain unverified.

## P5 implementation

### Reporting a problem

Open **Settings → Advanced → View Logs → Report a problem**, or use **Report a
problem** on the startup failure screen. Both paths open the same
[diagnostics preview](lib/widgets/problem_report_dialog.dart). The app applies
redaction locally. The log screen keeps the device header and the newest lines
within a 256 KiB limit. The startup screen uses the saved failure record.

**Copy Logs** and **Save logs** use the same reviewed text. **Open GitHub**
selects the repository’s [bug form](.github/ISSUE_TEMPLATE/bug_report.yml) and
fills in the app version and build number. The person reporting the problem
decides whether to paste an excerpt or attach a file. The preview and
[privacy policy](PRIVACY.md) explain who can read public reports.
Where the runner cannot open a browser, the dialog displays the link. tvOS
omits file export.

### Settings and integrations

- **Appearance** starts with Design Language. The old theme preference remains
  readable for existing installs. Explore now names Plex Discover in all 23
  locales. Unused donation, theme and log-upload strings were removed.
- **Playback** dropped the unused seek-completion callback chain and obsolete
  group playback terminology. The chapter sheet keeps its tested callback.
  Legacy preference names still let the app clear old room and relay settings.
- **Ratings** retain the four source labels used by
  [ratingSourceLabel](lib/utils/rating_utils.dart) for attributed scores.
  [Rating tests](test/utils/rating_utils_test.dart) cover those source keys.
- **Discord** uses playback text and timestamps when configured. The app has
  no poster upload or poster cache. The former log and poster server URL and
  its certificate exceptions are gone. The optional relay in `server/` has
  no default OAuth host.
- **Diagnostics** hide crash reporting and its debug controls unless a build
  enables Sentry and provides a DSN. Release jobs still generate split debug
  information and skip symbol uploads. The standalone uploader requires an
  explicitly configured host.
- **Supporter** remains off by default. The existing free unlock modes stay
  available. The purchase implementation is dormant and requires a custom
  build flag. Store setup is a separate product decision.

### Verification

918 Flutter tests passed, including redaction, local export, startup recovery,
Discord, settings, playback, music and remote navigation. The mpv channel
fixtures explicitly select the mock backend. These tests do not exercise
FVP or hardware decoding on a physical device. Targeted Dart analysis, seven Jellyfin
fixture tests and the build workflow checks passed.

**Release check still open.** The generated URL matches the local form and
version field. Verify the hosted form from a shipping build, attach reviewed
diagnostics and confirm a maintainer receives the report. Public submission,
device file pickers and browser handoff still need live verification.
