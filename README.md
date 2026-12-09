# Pocket Tickets

A third-party mobile client for Jira Cloud, built with Flutter. Not
affiliated with or endorsed by Atlassian.

- **My Tickets** with overdue count and filters.
- **Full ticket view**: description, custom fields, comments with `@`
  mentions, subtasks, attachments and status changes.
- **Search** by key, words, label or JQL.
- **Sample data** to try it with no account.
- Android 7.0 or newer. Dark by default, Material 3.

Jira Cloud only (REST API v3), signed in with **email and API token**. Jira
Server, Data Center, SSO and OAuth are not supported.

## Quick start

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
| [User guide](docs/src/user-guide.md) | Using the app and fixing common problems |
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
- Release builds are still signed with the debug key.

## Licence

[GNU General Public License v3.0](LICENSE).
