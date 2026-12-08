# Development

Run all commands from the repository root.

## Requirements

- Flutter 3.44 or newer
- Android SDK (the build targets API 36, minimum API 24, with Java 17)

## Run

```
flutter pub get
flutter devices
flutter run -d <device-id>
```

No Jira account is needed: tap **Try sample tickets**.

## Check your changes

```
flutter analyze
flutter test
```

Lints come from `flutter_lints`, with `prefer_const_constructors` turned off.

## Tests

| File | Covers |
| --- | --- |
| `test/app_flow_test.dart` | Moving between introduction, sign-in and app |
| `test/onboarding_test.dart` | The introduction |
| `test/tickets_test.dart` | My Tickets, filters, drafts |
| `test/jira_search_test.dart` | Live search requests |
| `test/jira_parsing_test.dart` | Parsing Jira responses |
| `test/rich_body_test.dart` | Rich text |
| `test/attachments_test.dart` | Attachments |
| `test/mentions_test.dart` | `@` mentions |
| `test/field_picker_test.dart` | Choosing and ordering fields |
| `test/long_names_test.dart` | Layout with long names |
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

```
flutter build apk
```

**The release build is currently signed with the debug key**
(`android/app/build.gradle.kts`). It is fine for your own testing, but set up
a release signing config before distributing it. Keep keystores and their
passwords out of Git.

The application id is `uk.sume.pockettickets`.

The version is set in `pubspec.yaml`. The **About** text in
`lib/screens/settings_screen.dart` repeats it by hand, so change both.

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
