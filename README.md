<div align="center">

<img src="site/assets/icon.png" width="96" alt="Pocket Tickets app icon">

# Pocket Tickets

**Jira in your pocket.**<br>
A free, open source, third-party Android app for Jira Cloud.

[![Latest release](https://img.shields.io/github/v/release/sm32d/pocket-tickets?color=2342b8&label=release)](https://github.com/sm32d/pocket-tickets/releases/latest)
[![Licence: GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-ff4fa8)](LICENSE)
[![Android 7.0+](https://img.shields.io/badge/android-7.0%2B-ffc928)](https://github.com/sm32d/pocket-tickets/releases/latest)

[**Download**](https://github.com/sm32d/pocket-tickets/releases/latest) ·
[Website](https://ptix.sume.uk) ·
[Help & Support](https://ptix.sume.uk/help/) ·
[Privacy](https://ptix.sume.uk/privacy/)

<br>

<img src="site/assets/screens/tickets.png" width="23%" alt="My Tickets list with overdue count and filters">
<img src="site/assets/screens/ticket.png" width="23%" alt="A ticket with status, people and labels">
<img src="site/assets/screens/read.png" width="23%" alt="Ticket description and subtasks">
<img src="site/assets/screens/search.png" width="23%" alt="Search with starred Jira filters">

<sub>Screenshots use sample data.</sub>

</div>

<br>

## What it does

| | |
| --- | --- |
| **Check** | Everything assigned to you, ordered by due date, with an overdue count. Search all pages and filter by project, status or priority. |
| **Act** | Change a ticket's status, assignee, priority, due date or labels. Expand the inline composer to full screen, format replies, mention people and attach files at the cursor. Edit your comments full screen or delete them and manage your own uploads. |
| **Read** | Open a ticket from a card or a shared Jira link. Copy or share its link. Read paged comment threads and embedded Jira filter results. Reorder custom fields and browse subtasks, linked issues and attachments. Attach screenshots and files up to 10 MB to the ticket. Back returns you to the card before the list refreshes. |
| **Offline** | Read up to 20 recent tickets and draft comments offline. Refresh before posting. Sign out to clear secure local copies and drafts. Switching Jira accounts clears saved tickets and drafts. |
| **Inbox** | Choose notification types for assigned and reported tickets, include direct mentions across Jira and track unread activity locally. Filter updated or reported tickets and set a Due by date. Pin tickets or reopen recent ones. A + on the Inbox badge means more pages are available. My Tickets searches include labels. |
| **Find** | Search by key, words or label, with results as you type, or choose JQL for your own queries. Run, star and save your Jira filters. |
| **Connect** | Check the site address and your organisation’s rules. Review the Terms of use and Privacy policy above Connect. |
| **Try first** | Tap **Try sample tickets** to look around with no account. |

Jira Cloud only (REST API v3), signed in with an **email and API token**. Jira
Server, Data Center, SSO and OAuth are not supported.

## Private by design

- Your token is kept in Android's secure storage and sent only to the Jira site
  you enter, over HTTPS.
- No analytics, ads or crash reporting, and no server of ours.
- The only permission is Internet.

> **An API token is a password.** Check the site address you enter, and never
> commit or share a token. Details in [Data and security](docs/src/security.md).

## Install

**Pocket Tickets 1.0.0** (build 8). See the [release notes](site/changelog/index.html#v1-0-0).

[Get it on Google Play](https://play.google.com/store/apps/details?id=uk.sume.pockettickets) or download the [signed APK for 1.0.0](https://github.com/sm32d/pocket-tickets/releases/download/v1.0.0/pocket-tickets-1.0.0.apk) and
open it on your phone. The [Help & Support](https://ptix.sume.uk/help/) page walks
through connecting your Jira site.

### Verify the APK before installing (optional)

To check that your download matches the APK published for this release,
install the [GitHub CLI](https://cli.github.com/) on your computer. If needed,
sign in with `gh auth login`. Open a terminal in the folder containing the APK and run:

```sh
gh release verify-asset v1.0.0 pocket-tickets-1.0.0.apk --repo sm32d/pocket-tickets
```

GitHub CLI fetches the signed release attestation automatically. Look for
**Verification succeeded!** and the expected version, `v1.0.0`. If verification
fails, don’t install the APK. Check the tag and filename, then download a fresh
copy from [GitHub Releases](https://github.com/sm32d/pocket-tickets/releases) and try again.

## Build from source

Requires Flutter 3.47 or newer. CI and Android releases use Flutter 3.50.3.
The release runner installs Android SDK Build Tools 36.0.0.
Branch pushes and pull requests check the dependency lockfile, formatting, analysis and tests.
For distribution, follow the [signed Android build guide](docs/src/signed-builds.md).
Pushing a [release tag](docs/src/signed-builds.md#release-from-a-git-tag)
runs checks and requests approval before publishing the APK and saving the
Play bundle as a GitHub Actions artifact for seven days.

```bash
flutter pub get
flutter devices          # find your device
flutter run -d <device-id>
```

Tap **Try sample tickets**, or connect your site with an
[API token](https://id.atlassian.com/manage-profile/security/api-tokens).

### Publish the website

Pull requests get Vercel previews. To publish `site/` to [ptix.sume.uk](https://ptix.sume.uk),
choose **Actions → Deploy website → Run workflow** on `main` after merging
and tick **Publish to ptix.sume.uk**. Leave it unticked to test on a separate URL.
See the [deployment setup](docs/src/development.md#publish-the-website).

## Documentation

| | |
| --- | --- |
| [Help & Support](https://ptix.sume.uk/help/) | Using the app and fixing common problems |
| [Changelog](https://ptix.sume.uk/changelog/) | What changed in each release |
| [Privacy policy](https://ptix.sume.uk/privacy/) | How the app, website, support and closed testing handle data |
| [Terms of use](https://ptix.sume.uk/terms/) | Free use, voluntary donations, account responsibilities and licence terms |
| [Data and security](docs/src/security.md) | What is stored and sent |
| [Security policy](SECURITY.md) | How to report a security issue privately |
| [Development](docs/src/development.md) | Running, testing, building |
| [Architecture](docs/src/architecture.md) | How the code fits together |
| [Jira API usage](docs/src/jira-api.md) | Endpoints and queries |
| [Android integration](docs/src/android.md) | Native code and method channels |

## Known limitations

- Complex custom fields, such as SLA timers and the Development panel, do not
  appear.
- Rich text keeps bold, italics, headings, links, mentions, lists, tables, code,
  quotes, panels and files. Text colours, highlights and side-by-side columns
  show as plain text.
- Attachments over 30 MB that are not images must be opened in Jira.

## Licence

[GNU General Public License v3.0](LICENSE).

Pocket Tickets is a third-party app. It is not affiliated with, endorsed by or
sponsored by Atlassian. Jira and Atlassian are trademarks of Atlassian.
