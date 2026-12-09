# Pocket Tickets

A third-party mobile client for Jira Cloud, built with Flutter. Not
affiliated with or endorsed by Atlassian.

**Website and guide:** [ptix.sume.uk](https://ptix.sume.uk) ·
**Download:** [latest release](https://github.com/sm32d/pocket-tickets/releases/latest) (Android 7.0+)

<p>
  <img src="site/assets/screens/tickets.png" width="23%" alt="My Tickets list with overdue count and filters">
  <img src="site/assets/screens/ticket.png" width="23%" alt="A ticket with status, people and labels">
  <img src="site/assets/screens/read.png" width="23%" alt="Ticket description and subtasks">
  <img src="site/assets/screens/search.png" width="23%" alt="Search with JQL mode">
</p>

Screenshots use sample data.

- **My Tickets** with overdue count and filters.
- **Full ticket view**: description, custom fields, comments with `@`
  mentions, subtasks, attachments and status changes.
- **Search** by key, words, label or JQL.
- **Sample data** to try it with no account.
- Android 7.0 or newer. Dark by default, Material 3.

Jira Cloud only (REST API v3), signed in with **email and API token**. Jira
Server, Data Center, SSO and OAuth are not supported.

## Install

Download the signed APK from the
[latest release](https://github.com/sm32d/pocket-tickets/releases/latest) and
open it on your phone. The [user guide](https://ptix.sume.uk/guide/) walks
through connecting your Jira site.

## Build from source

Requires Flutter 3.44 or newer.

```bash
flutter pub get
flutter devices          # find your device
flutter run -d <device-id>
```

Tap **Try sample tickets**, or connect your site with an
[API token](https://id.atlassian.com/manage-profile/security/api-tokens).

## Documentation

| | |
| --- | --- |
| [User guide](https://ptix.sume.uk/guide/) | Using the app and fixing common problems |
| [Privacy policy](https://ptix.sume.uk/privacy/) | What the app and website collect (nothing) |
| [Terms of use](https://ptix.sume.uk/terms/) | The terms for using the app |
| [Data and security](docs/src/security.md) | What is stored and sent |
| [Development](docs/src/development.md) | Running, testing, building |
| [Architecture](docs/src/architecture.md) | How the code fits together |
| [Jira API usage](docs/src/jira-api.md) | Endpoints and queries |
| [Android integration](docs/src/android.md) | Native code and method channels |

## Security

**An API token is a password.** It is kept in secure storage on your phone and
sent over HTTPS to the site you enter, so check the address. Never commit or
share a token. See [Data and security](docs/src/security.md).

## Known limitations

- Lists load 50 tickets at a time.
- Some custom field types from Marketplace apps or Jira Service Management
  may not appear.
- Rich text keeps links, mentions, lists, tables, code blocks and files; other
  formatting shows as plain text.
- Attachments over 30 MB that are not images must be opened in Jira.
- Ticking a subtask only works with sample data.

## Licence

[GNU General Public License v3.0](LICENSE).
