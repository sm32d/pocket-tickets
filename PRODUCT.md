# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

Any Jira Cloud user, working with their tickets from a phone.

## Product Purpose

A third-party mobile client for Jira Cloud. Four jobs matter equally:

- Check my tickets: what is assigned, open and overdue.
- Act on a ticket: change status, assignee, priority, due date or labels, add comments and attach screenshots or files up to 10 MB to the ticket. Comments start in a compact field. Focus or a draft reveals the toolbar and send action. The field can expand to full screen with the same draft. The comment composer supports rich text, mentions and files at the cursor. Users can edit their own comments full screen, change formatting or delete comments and upload corrections or delete their own files. Attachments page four at a time.
- Read full details, including custom fields and linked issues.
- Find any ticket by text, JQL or a saved Jira filter, and save or star filters.

## Operating Context

- Connect with site URL, email and API token, or try the app with sample data and no credentials.
- Sign-in warns where the token goes and asks users to check organisational approval. The agreement notice and links to the Terms of use and Privacy policy sit above Connect.
- Screens: Onboarding (ending in the sign-in form), My Tickets, Inbox, Ticket detail, Search, Settings.
- Ticket detail opens from a card, a shared ticket link or a supported Android web link. My Tickets, Inbox and Search refresh after the return transition finishes.
- Ticket detail fields can be chosen and reordered; the choice is saved on the device.

## Capabilities and Constraints

- Built with Flutter. Android is the only target.
- Jira Cloud only (REST API v3). Jira Server and Data Center are not supported.
- Auth is email plus API token. No SSO or OAuth.
- The token is kept only in secure storage on the device and sent only to the user's own Jira site over HTTPS.
- Inbox opens on Notifications. Activity is limited to tickets assigned to or reported by the signed-in user plus direct mentions on any visible ticket, with device-local read state and event choices. Updated and Reported by me have separate filters. Due by remembers its deadline. A + on the Inbox badge means more pages are available. My Tickets searches include labels.
- Inbox → Recent opens secure offline copies of up to 20 tickets. Draft comments survive restarts. Switching Jira accounts clears saved tickets and drafts. Users decide when to post or resend.
- Lists load 50 results at a time, with "Load more". My Tickets searches and filters fetch remaining pages automatically. Ticket detail checks comment totals and retrieves missing pages.
- Standalone Jira search links in descriptions and comments show a table of matching tickets.
- Rich text keeps bold, italics, headings, links, lists, tables, code, quotes, panels, images and files. Text colours, highlights and side-by-side columns show as plain text.
- Complex custom fields, such as SLA timers and the Development panel, do not appear.

## Brand Commitments

- Name: Pocket Tickets.
- Must state that it is not affiliated with or endorsed by Atlassian.
- Follows the phone's light or dark theme by default, Material 3.

## Evidence on Hand

- Sample tickets in `lib/data/sample_issues.dart` are made up and must stay labelled `SAMPLE` in the UI.
- There are no testimonials, usage figures or customer claims; do not invent any.

Settings opens Help & Support at /help/.
