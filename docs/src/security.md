# Data and security

This page describes what the code does. It is not a legal privacy policy.

## Your API token is a password

Anyone who has it can do in Jira whatever you can. Do not paste it into
chats, tickets or screenshots. If it leaks, revoke it at
<https://id.atlassian.com/manage-profile/security/api-tokens>, create a new
one, then sign out in the app and connect again.

If your Jira belongs to an employer or client, check that they allow access
from your phone.

## Where data is sent

- Requests go over HTTPS to the site you type, with your email and token in a
  Basic Auth header. The app does not check that the address ends in
  `atlassian.net`, so type it carefully: whatever host you enter receives the
  token.
- Jira requests disable automatic redirects. Sign-in requires a host, rejects embedded credentials and uses the HTTPS origin. A verified account switch clears account data as on sign-out.
- Attachment downloads use `redirect=false`, so the site sends the file
  itself.
- Links in ticket text open in your browser or email app only when you tap
  them.
- The app's dependencies include no analytics, advertising or crash reporting
  packages.

## What is stored on the phone

Saved with `flutter_secure_storage` using its default Android options: values
are encrypted with AES, and that key is protected by an RSA key held in the
Android Keystore. The manifest disables Android cloud backup
(`android:allowBackup="false"`) and the backup / data-extraction rules exclude
the storage used by the app from Android cloud backup and device transfer.
These exclusions were absent in 0.6.1.

| Storage key | Content | Removed on sign out |
| --- | --- | --- |
| `jira_api_token` | API token | Yes |
| `jira_site_url` | Site address | Yes |
| `jira_email` | Email | Yes |
| `offline_recent_v1` | Up to 20 recent ticket snapshots and fetch times (512 KB each, 2 MB total) | Yes |
| `offline_drafts_v1` | Draft text, formatting, mention names and account IDs, pending delivery flags | Yes |
| `inbox_preferences_v1` | Event choices, deadline, filters including names and project keys, up to 2,000 read event IDs | Yes |
| `inbox_pins` | Up to 50 pinned ticket keys | Yes |
| `recent_searches` | Last six searches | Yes |
| `hidden_ticket_fields` | Fields switched off | Custom field names only |
| `ticket_field_order` | Field order | Custom field names only |
| `onboarding_seen:v1` | Whether the introduction was shown | Yes |
| `field_tip_seen:v1` | Whether the "choose fields" card was dealt with | Yes |
| `theme_mode` | Dark, light or system | No |

Full screen state and previews use a separate memory cache. Saved snapshots contain standard ticket fields, people, comments, subtasks and issue links. They can remain available offline after permission changes. A 403 or 404 on a ticket fetch removes its saved copy. A 401 keeps it for reauthentication. Switching to sample mode hides live snapshots and drafts. Saving or starring a filter changes it
in your Jira account.

## Opened and shared files

To open or share an attachment, the app writes a copy to its cache folder
(`attachments/`) and grants the receiving app permission to read that file.
Copies stay until you sign out or Android clears the cache. An app you shared
a file with may keep its own copy.

## Permissions

The app's own manifest asks for one Android permission: `INTERNET`.

## Signing out

**Sign out** deletes the items marked above, unposted comments,
picture previews and the cached attachment copies. It does not revoke the
token with Atlassian; do that on the API tokens page if you need to.

Android grants access to the selected document via ACTION_OPEN_DOCUMENT. The app reads up to 10 MB in memory and sends the name and file to Jira only after confirmation. No broad storage permission is used.

Incoming links must match the current HTTPS origin. Only a validated key is used for ticket lookup. Outgoing ticket shares contain the site and key.

For comment media the app reads the redirect header from Jira without following it. Only the file identifier is used. It does not store the signed redirect URL. Pending comment uploads are limited to 20 MB of file bytes in memory.
