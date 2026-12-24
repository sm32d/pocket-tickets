# Play data safety review

Optional attachments can include photos, videos, audio, documents and other files. Users choose a file and confirm sending it to their Jira site for ticket collaboration. The app uses HTTPS and keeps upload bytes in memory. Sample mode sends no files. Jira controls server retention. Review these categories when completing the Play form.

Text shared into Pocket Tickets is parsed locally. Outgoing ticket links disclose the Jira site and ticket key to the recipient selected by the user.

Optional inbox pins store up to 50 ticket keys in secure storage. Keys are sent to the connected Jira site for lookup and removed locally at sign-out.

Offline snapshots and draft text with selected mention names and IDs persist in secure storage on the device. Opening Recent reads local data. Refresh fetches from the connected site. Drafts are sent to Jira only when the user posts. Sign-out deletes snapshots and drafts.

Inbox stores chosen event types, deadline, filters (including selected project keys and assignee names) and up to 2,000 read identifiers locally in secure storage. Deadline and pinned keys may appear in Jira searches. No push service, background polling or notification permission is added. Sign-out removes these values.

Draft formatting stays in secure storage with the draft. Pending file bytes remain in memory. Confirmed uploads go to Jira before posting comments. Deleting a comment does not remove its files.

A verified change of site or email clears local account data, including searches, custom field names and cached files. Inbox searches can include the selected update period and open status.

Successful ticket edits update saved fields. Ticket fetches returning 403 or 404 remove the saved copy. An authentication failure (401) leaves it in secure storage.
