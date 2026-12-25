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
    │   └── FiltersScreen
    └── SettingsScreen

screens and widgets ──> JiraApiService ──> Jira Cloud, or sample data
                    └─> preference classes ──> secure storage
                    └─> platform channels ──> MainActivity.kt
```

## Layout of `lib/`

| Path | Contents |
| --- | --- |
| `main.dart` | Root widget, session restore, which screen shows |
| `theme.dart` | Themes (Material 3 Expressive via `material_ui`: 2025 typography, Expressive buttons and FAB, `SpringCurve` motion), wallpaper colour, shared shapes and colours |
| `models/issue.dart` | `Issue` and related types, Jira JSON parsing, rich text extraction |
| `models/saved_filter.dart` | `SavedFilter`, a filter saved in Jira |
| `models/mentions.dart` | Splitting comment text at mentions |
| `data/sample_issues.dart` | Made-up tickets, statuses and saved filters |
| `services/jira_api_service.dart` | Session, requests, sample mode, in-memory ticket cache (last 20, cleared on sign out or low memory) |
| `services/*_prefs.dart`, `search_history.dart` | Saved choices |
| `services/device_files.dart` | Calls into Android for files and links |
| `screens/` | One file per screen |
| `widgets/` | Shared interface pieces |
| `widgets/screen_reveal.dart` | The onboarding-to-sign-in swap: the new screen grows out of the button pressed |
| `widgets/open_from.dart` | `Motion` (shared timings and curves), `OpenFromRoute`, `showOpenFromDialog`, `sheetMotion` and `OpenOrigin` |

## Motion

Every open and close grows out of what was touched and folds back into it, as the onboarding does.

- `OpenFromRoute` keeps the source still and reveals the destination with a rounded rectangle and a fading cover. With no origin it uses the platform transition. With system animations off it shows the page directly.
- My Tickets, Inbox and Search wait for `route.completed` before refreshing so the source card stays in place throughout the return.
- `OpenOrigin` remembers what was last touched. A tapped card marks its own rectangle (`mark`); anything else falls back to a pill round the last touch (`takeRectOrTouch`). The next route takes it once, so callers pass no rectangles. `main.dart` starts it listening.
- `showOpenFromDialog` replaces `showDialog`: the dialog scales out of the touch point and back.
- Bottom sheets use `sheetMotion`, one shared curve and duration.
- Switching tabs settles the new page in with a short fade and rise.
- All timings are in `Motion`; keep new transitions on them.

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
on the last page. Saved filters page the same way, as a `FilterPage`.

A sample filter carries its own test of a ticket, as sample data cannot run
JQL. One saved in sample mode searches for the words that were typed.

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
| `U+E010`–`U+E019` | Bold, italic, strikethrough, underline and inline code, each an on and an off marker |
| `U+E01A`–`U+E01B` | Heading; the level is the digit after the start marker |
| `U+E01C`–`U+E01D` | Quotation |
| `U+E01E` | Horizontal rule |
| `U+E01F`–`U+E020` | Panel; its kind is the letter after the start marker |

Text styles sit outside a link's markers, so the words inside a link stay
plain. Dates are written out as text, and an expand section keeps its title as
a bold line.

`RichBody` reads the markers back into widgets. If you add a marker, update
both sides, and the address pattern in `_ProseState`, which stops at the
range. Block markers (tables, code, pictures, rules, panels) are split out
first; the rest are read by `_ProseState` as styles switched on and off.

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

RichBody recognises standalone search links outside code blocks. Each filter table keeps its own results and paging state.

Ticket detail calls pickAttachment on the files channel and asks for confirmation before passing bytes to JiraApiService. Sample tickets retain only attachment metadata.

HomeScreen consumes pending Android links after connection and when notified. Search and RichBody share the same ticket key parser.

InboxScreen loads the selected view when visible. JiraApiService keeps pin keys in secure storage and uses secure snapshots for live Recent and the in-memory ticket cache for sample Recent. JiraApiService serialises writes, restores drafts and selected mentions with the live session, and records uncertain posts before submitting. Sample pins stay separate.

My Tickets follows page tokens while a filter or search is active. Issue preserves comment offsets and totals. Ticket detail replaces partial comments only after retrieving a complete thread with distinct IDs.

InboxEvent turns returned comments, attachments and expanded histories into per-ticket event IDs. InboxScreen sorts and deduplicates results and reports the loaded unread count to HomeScreen. Preferences and read identifiers follow the same secure session lifecycle as drafts. Sample activity is generated locally.

MentionController tracks formatting per UTF-16 offset and adjusts file positions during edits. commentBlocks produces ADF paragraphs and bullet lists. Pending file bytes and uploaded references live in the session. PageReveal clips the full-screen composer above the mounted ticket. The keyed text field retains focus and selection. Inline and full-screen creation share the ticket’s MentionController, staged files and submission logic. The full-screen comment editor groups adjacent styled text and hard breaks in a MentionController, then writes changes to a copy of the Jira document. It preserves mention and media nodes and keeps edits open if Jira rejects the save.

JiraApiService shares account cleanup between sign-out and verified changes of HTTPS origin or case-insensitive email. Its HTTP helpers disable automatic redirects.

Successful due date, label, priority, assignee and subtask changes patch the corresponding saved fields within the existing size limits. The saved time still records the last fetch. Pending file offsets use filenames and uploaded offsets use attachment IDs in separate namespaces.
