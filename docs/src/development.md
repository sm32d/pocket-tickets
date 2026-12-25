# Development

Run all commands from the repository root.

## Requirements

- Flutter 3.47 or newer
- Android SDK (the build targets API 36, minimum API 24, with Java 17)

## Run

```
flutter pub get
flutter devices
flutter run -d <device-id>
```

No Jira account is needed: tap **Try sample tickets**.

## Check your changes

When changing Android storage, check both `backup_rules.xml` and `data_extraction_rules.xml`. Use test data to verify a restored installation starts signed out.

Branch pushes and pull requests run these checks with read-only repository
access. Fork runs from external contributors need maintainer approval.
Only a version tag push can start the Android release job.

```
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
```

Lints come from `flutter_lints`, with `prefer_const_constructors` turned off.

Direct pushes to `main` are allowed. GitHub blocks force pushes and deletion
of `main`, and prevents moving or deleting existing `v*` tags. Check the
version and commit before creating a tag.

Dependabot checks Pub and GitHub Actions weekly and Gradle monthly. Review
the proposed changes and CI results before merging. Pin actions to full
commit SHAs when editing workflows.

## Tests

| File | Covers |
| --- | --- |
| `test/app_flow_test.dart` | Moving between introduction, sign-in and app |
| `test/onboarding_test.dart` | The introduction |
| `test/tickets_test.dart` | My Tickets, filters, drafts |
| `test/jira_search_test.dart` | Live search requests |
| `test/search_screen_test.dart` | Search as you type, recent searches, JQL mode, examples and errors, leaving a filter |
| `test/jira_parsing_test.dart` | Parsing Jira responses |
| `test/rich_body_test.dart` | Code blocks in rich text |
| `test/rich_text_test.dart` | Bold, italics, headings, quotes, panels, rules, dates and expand titles |
| `test/priority_test.dart` | Changing priority: allowed values, request, refusal, undo |
| `test/comments_layout_test.dart` | Comment blocks, folding, Expand all, times, app accounts |
| `test/ticket_layout_test.dart` | Compact empty fields, the Comment button shrinking, the priority chip, the type with the dates |
| `test/due_date_test.dart` | Setting and clearing the due date: request, refusal, picker, undo |
| `test/labels_test.dart` | Adding and removing labels, spaces refused, undo |
| `test/subtasks_test.dart` | Ticking subtasks on live Jira and in sample mode |
| `test/assignee_test.dart` | Changing the assignee: requests, refusals, picker and undo |
| `test/links_test.dart` | Linked issues: parsing and opening |
| `test/field_tip_test.dart` | The one-time card offering to choose fields |
| `test/attachments_test.dart` | Attachments |
| `test/mentions_test.dart` | `@` mentions |
| `test/field_picker_test.dart` | Choosing and ordering fields |
| `test/long_names_test.dart` | Layout with long names |
| `test/settings_test.dart` | Settings: sign-in from Settings, retrying an unreachable Jira, sign out, version matches `pubspec.yaml` |
| `test/theme_test.dart` | Saved theme choice, avatar initials |
| `test/fixes_test.dart` | Lists, links, tables, closing tickets, search history and other fixes |

`JiraApiService` accepts an `http.Client`, so tests can answer requests
without a network.

## Documentation

API reference, generated from the `///` comments:

```
dart doc
```

It is written to `doc/api/`, which is not committed. With Flutter 3.44.7
(dartdoc 9.0.4, on Windows) this currently stops with a `RangeError` inside
dartdoc, so no reference is generated. The `///` comments still show in your
editor.

These pages are plain Markdown and can be read as they are. To browse them as
a searchable site, install [mdBook](https://rust-lang.github.io/mdBook/) and
run:

```
mdbook serve docs
```

The built site goes to `docs/book/`, which is not committed.

## Build

The release runner uses `$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager`
to install Android SDK Build Tools 36.0.0 before signing and verification.

Follow [Signed Android builds](signed-builds.md) to create and verify the
Play bundle and the downloadable APK. The [tag workflow](signed-builds.md#release-from-a-git-tag)
uses Flutter 3.50.3. Both jobs verify the Linux SDK archive before extracting it.
When upgrading Flutter, update the shared `install-flutter` step in
`.github/workflows/release.yml` with the version, archive URL and SHA-256
from the [Flutter Linux release manifest](https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json).

The release build is signed with your upload key when `android/key.properties`
exists. Without it, the build falls back to the debug key, which is fine for
your own testing but not for distributing (`android/app/build.gradle.kts`).
`key.properties`, `*.jks` and `*.keystore` are ignored by Git; keep keystores
and their passwords out of it.

The application id is `uk.sume.pockettickets`.

The version is set in `pubspec.yaml`. The `appVersion` constant in
`lib/screens/settings_screen.dart` repeats it for the **About** text, so change
both; `test/settings_test.dart` fails if they differ.

## Publish the website

Vercel's `ptix` project uses `site/` as its root. Keep the Git integration
connected for pull request previews. `site/vercel.json` disables automatic
Git deployments from `main`, so merging and releasing Android leave the
production website unchanged.

In GitHub, restrict the `website-production` environment to the `main` branch.
Store a Vercel token scoped to the project’s team as the environment secret
`VERCEL_TOKEN`. The workflow pins the team and project IDs.

After checking the preview, choose **Actions → Deploy website → Run workflow**
and select `main`. By default the workflow stages a production build with
`--skip-domain`. Check the URL in the run summary. To update
[ptix.sume.uk](https://ptix.sume.uk), run it again with **Publish to ptix.sume.uk**
ticked. This builds the current tip of `main` again, so check the commit first.

## iOS

There is no iOS project in the repository and iOS is not supported. You can
generate one with `flutter create --platforms=ios .`, but opening and sharing
attachments, opening links and wallpaper colours depend on Android code and
will not work. See [Android integration](android.md).

## Conventions

- Screens report failures from `JiraApiException`; make new requests go
  through the helpers in `jira_api_service.dart` so errors are converted.
- Support sample mode in every new service method.
- Never log or print the API token.
- Sample tickets must stay made up and labelled `SAMPLE`.

Test Attach file with a screenshot, cancellation and a file over 10 MB on Android. Use sample tickets to avoid posting to Jira.

Test both a cold start and an already running app with a shared Jira ticket URL. Check a different site is declined and Open in Jira does not loop back.

When testing Android links, include a mixed-case Atlassian host and check that opening the ticket externally avoids a loop back to the app.
