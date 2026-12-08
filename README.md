# Pocket Tickets

An unofficial mobile client for Jira Cloud, built with Flutter. Not
affiliated with or endorsed by Atlassian.

- **Jira Cloud only** — REST API v3, host `your-site.atlassian.net`.
  Jira Server and Data Center are not supported.
- **Auth: email + API token (Basic Auth).** No SSO or OAuth.
- **Full ticket view.** Description, custom fields, comments, subtasks,
  attachments, labels and status changes.
- **Dark mode by default** (light and system are also available), Material 3.

Sample tickets are made up and labelled `SAMPLE` in the UI.

## Screens

| Tab / screen | What it does |
| --- | --- |
| Connect | Site URL + email + API token, or "Use sample data" to try it with no credentials. Verifies live credentials with `GET /rest/api/3/myself` before saving them. |
| My Tickets | Issues assigned to you (`assignee = currentUser() AND statusCategory != Done`). Search box, filter chips for project / status / priority, open + overdue counts, pull-to-refresh. Tap a ticket for the full detail view. |
| Ticket detail | Full description, status dropdown (real transitions from the API in live mode), assignee / reporter, due date, labels, subtasks with checkboxes, attachments, full comments thread, and an Add Comment field where typing `@` suggests people to mention. The sliders button chooses which fields to show, including custom ones, with search, drag-to-reorder and A–Z sort; the choice is saved on the device. |
| Search | Free-text search across all tickets, plus a JQL mode (live mode only) for queries like `project = WEB AND status = "In Progress"`. |
| Settings | Connection status, site + email, mock / live toggle, sign out (deletes the saved token). |

## How to run

Requires Flutter 3.44 or newer.

```bash
flutter pub get
flutter devices          # find your device
flutter run -d <device-id>
```

The Android project is included. For iOS (needs a Mac and Xcode),
generate it first with `flutter create --platforms=ios .`, then set your
own signing team in Xcode. iOS has not been tested.

Release build: `flutter build apk`. The Android application id is
`uk.sume.pockettickets`.

## Switching from sample data to live

1. Create an API token at https://id.atlassian.com/manage-profile/security/api-tokens
   (Atlassian account → Security → API tokens → Create). Copy it once —
   you can't view it again.
2. Open the app and tap through the introduction (or Skip) to **Connect to Jira**.
3. Enter exactly three things:
   - **Jira site URL:** `https://your-site.atlassian.net`
   - **Email:** the email on your Atlassian account
   - **API token:** the token from step 1
4. Tap **Connect to Jira**. The app checks the credentials, then saves
   them and opens My Tickets.

You can switch back to sample data any time in **Settings → Use sample
data**. Switching from sample back to live needs a saved token — if you
signed out, the introduction returns and ends in the same three fields.

## Security — read this

- **An API token is a password.** Anyone with it can act as you in Jira.
- It is stored only in `flutter_secure_storage` — iOS Keychain on
  iPhone, Encrypted SharedPreferences / Keystore on Android. It is
  never written to a file, never committed, never logged, and only sent
  to your own Jira site over HTTPS as a Basic Auth header.
- **Never commit a token.** `.gitignore` already excludes `.env` files.
  Don't paste a token into a screenshot, chat message or ticket.
- If a token ever leaks, revoke it immediately at
  https://id.atlassian.com/manage-profile/security/api-tokens and
  create a new one. Then sign out in the app and reconnect.
- The app only requests what your Jira account can already do — a
  token inherits your permissions. It can't see projects you can't.
- If your Jira belongs to an employer or client, check that they allow
  access from your device before connecting.

## Project layout

```
lib/
  main.dart                    App entry, session restore
  theme.dart                   Material 3 light and dark themes
  models/
    issue.dart                 Issue / Comment / Subtask / Attachment, Jira v3 fromJson,
                               ADF description -> plain text
  services/
    jira_api_service.dart      Jira Cloud v3 calls (myself, search/jql, issue,
                               transitions, comments), secure token storage,
                               mock mode returning sample data
    device_files.dart          Hands an attachment to another app on the phone
    field_prefs.dart           Saved choice of ticket detail fields
    theme_prefs.dart           Saved light / dark / system choice
  data/
    sample_issues.dart         8 SAMPLE tickets (WEB / OPS / SUP), relative due dates
  screens/
    onboarding_screen.dart     Introduction, shown first and after sign out
    sign_in_page.dart          Its last step: site URL + email + API token
    home_screen.dart           Bottom nav: My Tickets / Search / Settings
    tickets_screen.dart        My Tickets list, search + filter chips, refresh
    ticket_detail_screen.dart  Full ticket view, status change, add comment
    search_screen.dart         Text search + JQL mode
    settings_screen.dart       Connection status, mock/live toggle, sign out
    image_viewer_screen.dart   Full-screen image attachment
  widgets/
    issue_card.dart            Ticket row, status badge, priority + due chips, avatar
    attachments.dart           Attachment rows and inline images
    rich_body.dart             Rich text with code blocks, images and files
    field_picker.dart          Choose and reorder ticket fields
    error_view.dart            Error message view
```

## Known limitations

- Lists show the first 50 results.
- Custom fields: rich text and Atlassian's standard field types are
  shown. Fields of other types added by Marketplace apps or Jira Service
  Management (such as request forms) may not appear.
- Rich text is shown as plain text apart from code blocks (no bold,
  tables or syntax colouring).
- Attachments over 30 MB that are not images must be opened in Jira.
- Ticking a subtask only works with sample data.
