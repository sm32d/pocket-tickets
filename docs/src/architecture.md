# Architecture

A single Flutter app with no state management package. Screens are
`StatefulWidget`s that share one `JiraApiService`, passed down through
constructors.

```
main.dart (JiraMobileApp)
├── OnboardingScreen ── SignInPage
└── HomeScreen
    ├── TicketsScreen ──┐
    ├── SearchScreen ───┴── TicketDetailScreen ── ImageViewerScreen
    └── SettingsScreen

screens and widgets ──> JiraApiService ──> Jira Cloud, or sample data
                    └─> preference classes ──> secure storage
                    └─> platform channels ──> MainActivity.kt
```

## Layout of `lib/`

| Path | Contents |
| --- | --- |
| `main.dart` | Root widget, session restore, which screen shows |
| `theme.dart` | Themes, wallpaper colour, shared shapes and colours |
| `models/issue.dart` | `Issue` and related types, Jira JSON parsing, rich text extraction |
| `models/mentions.dart` | Splitting comment text at mentions |
| `data/sample_issues.dart` | Made-up tickets and statuses |
| `services/jira_api_service.dart` | Session, requests, sample mode |
| `services/*_prefs.dart`, `search_history.dart` | Saved choices |
| `services/device_files.dart` | Calls into Android for files and links |
| `screens/` | One file per screen |
| `widgets/` | Shared interface pieces |

## Startup and session

1. `JiraMobileApp` calls `restoreSavedSession()`. With a saved site, email and
   token it goes straight to `HomeScreen`. It does not check the token then;
   the first request does.
2. Otherwise it shows `OnboardingScreen`, starting at the sign-in form if the
   introduction has been seen.
3. `connect()` verifies live details before saving them.

Sample sessions are never saved. Switching a live session to sample data in
Settings lasts until the app restarts.

## Sample mode

`JiraApiService` methods check `isMock` and work on an in-memory copy of
`sampleIssues()`. Screens call the same methods in both modes. Changes persist
until sign out or restart.

## Errors

The HTTP helpers turn timeouts, network failures, bad addresses and non-2xx
responses into `JiraApiException`, using Jira's own message when it sends one.
Screens show it with `ErrorView` or a snack bar. A `statusCode` of 401 offers
**Sign in again** instead of **Retry**.

## Paging

Searches return an `IssuePage`: a read-only list with a `more` callback, null
on the last page.

## Rich text

Jira sends rich text as Atlassian Document Format (ADF). `extractText()`
flattens it to a string, marking structure with private-use characters:

| Range | Marks |
| --- | --- |
| `U+E000`–`U+E001` | Code block |
| `U+E002`–`U+E004` | Picture or file, by name or attachment id |
| `U+E005`–`U+E007` | Link text and address |
| `U+E008`–`U+E00B` | Table, rows and cells |
| `U+E00C`–`U+E00D` | Mention |

`RichBody` reads the markers back into widgets. If you add a marker, update
both sides, and the address pattern in `_ProseState`, which stops at the
range.

Pictures in ADF often have no file name. When a ticket is fetched with
`renderedFields`, the attachment ids in Jira's HTML are matched to the
pictures in order, only if the counts agree.

## Field preferences

Ticket sections have ids: the built-in names, or `custom:<name>`. Hidden ids
are stored, not shown ones, so a field you have never seen appears by default.
`FieldPrefs.arrange` places fields the saved order does not mention next to
their default neighbours.

## Concurrency

The list screens number each load or search and ignore answers from older
ones. The mention strip waits 250 ms after typing and drops stale results.
