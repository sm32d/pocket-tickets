# CLAUDE.md

Pocket Tickets: a free, open source, third-party Android client for Jira Cloud (REST API v3, email + API token). Flutter app, package name `jira_mobile`. Mock-first: "Try sample tickets" works with no account.

Read `PRODUCT.md` (purpose, users, screens) and `DESIGN.md` (design system) before UI work.

## Layout

- `lib/main.dart`, `lib/theme.dart`: entry point and theme
- `lib/screens/`: Onboarding, sign-in, My Tickets, Ticket detail, Search, Settings, image viewer
- `lib/services/`: `jira_api_service.dart` (all Jira HTTP), plus small prefs services (field, theme, onboarding, search history)
- `lib/models/`, `lib/widgets/`, `lib/data/sample_issues.dart` (sample-mode data)
- `test/`: widget and unit tests, one file per feature area
- `docs/src/` (mdBook): `introduction`, `user-guide`, `architecture`, `development`, `jira-api`, `android`, `security`, plus `SUMMARY.md`
- `site/` (website: `index.html`, `guide/`, `privacy/`, `terms/`), `store-assets/` (Play listing), `README.md`
- `PRODUCT.md`, `DESIGN.md`: product and design source of truth
- `android/`: Android build; contains release signing config

## Commands

```powershell
flutter pub get
flutter run -d <device-id>
flutter analyze
flutter test
dart format lib test
```

## Definition of done

Before calling a change finished, all of these must pass:

1. `dart format lib test` leaves no diff
2. `flutter analyze` is clean
3. `flutter test` passes

4. Docs are updated (see below)

For UI changes, also say whether you checked it on a device or emulator; if not, say so.

## Keep docs up to date

Docs are part of the change, not a follow-up. In the same commit as the code, update every doc the change affects, internal and public. Before finishing, ask: what did this change, and who reads about it?

| If the change touches... | Update |
| --- | --- |
| Features, screens, flows, settings, UI copy | `docs/src/user-guide.md`, `site/guide/index.html`, `README.md` feature table, `site/index.html`, `PRODUCT.md` |
| Colours, type, components, motion | `DESIGN.md` |
| Code structure, new services, models or state | `docs/src/architecture.md` |
| Jira endpoints, queries, fields, auth | `docs/src/jira-api.md` |
| Stored data, permissions, network destinations, tokens | `docs/src/security.md`, `site/privacy/index.html`, and the Play data-safety answers in `store-assets/` |
| Native Android code, manifest, build config | `docs/src/android.md`, `docs/src/development.md` |
| Build, test or run steps, tooling, Flutter version | `docs/src/development.md`, `README.md` build section |
| Terms, licence, support contact | `site/terms/index.html`, `README.md` |
| Release (with approval) | version and download links in `README.md` and `site/index.html`, store listing text in `store-assets/`, and a new entry at the top of `site/changelog/index.html` (also its contents list and "Last updated" date) |

- **User guide:** any change to what someone can see or do in the app goes into both `docs/src/user-guide.md` and `site/guide/index.html` in the same commit. Before finishing, check every new button, screen and message against both, and add or retake the guide's screenshots where they help.
- New or renamed doc pages must be added to `docs/src/SUMMARY.md` and linked from `README.md` where relevant.
- The public guide, README and website must agree with each other and with the app. Check that screenshots and sample-data captions still match the UI; flag any that are stale rather than silently leaving them.
- Never claim in public docs something the code does not do (especially privacy and security statements).
- If a change needs no doc update, say so in one line in the reply.
- When asked to audit docs, compare them against the code and list the drift before editing.

## Rules

- **Secrets:** never log, print, commit or hardcode API tokens, emails or site URLs. The token goes only to the user's own Jira site over HTTPS and is stored with `flutter_secure_storage`. Add no analytics, crash reporting, ads or other network destinations. The only Android permission is Internet; do not add more.
- **Release and signing:** do not touch keystores, signing config, `key.properties`, or the `version:` in `pubspec.yaml` without asking.
- **Design:** follow `DESIGN.md` and `PRODUCT.md`. Use the `impeccable` skill for UI design work.
- **Scope:** minimal diffs for code. The docs sweep above is the exception: always do it. `site/`, `docs/` and `store-assets/` are edited as part of a change, not on their own. No refactors, new abstractions or new dependencies unless asked. Keep Jira calls in `jira_api_service.dart`.
- **Sample mode:** new features should work with `sample_issues.dart` data as well as live Jira.

## Git

- Commit small, logical changes yourself on `main`, with short imperative messages in the style of the log (e.g. "Add screenshots, website links and install steps to the README").
- No Claude or AI attribution in commits or PRs: no `Co-Authored-By`, no "Generated with" lines.
- Never push without being asked.

## Style

- British spelling in copy, comments and docs ("licence", "centred").
- Keep replies terse. When choosing between approaches, give a one-line reason for the pick.
