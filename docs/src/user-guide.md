# Help & Support

## Getting started

The first time you open the app, a three-page introduction appears. Use
**Next** or **Skip** to move on.

### Try it with sample tickets

Tap **Try sample tickets**. No account is needed. Everything you see is made
up and marked `SAMPLE`. Changes last until the app is closed.

### Connect your Jira

1. Create an API token at
   <https://id.atlassian.com/manage-profile/security/api-tokens>. The
   **Create an API token** link on the sign-in form opens this page. Copy the
   token when it is shown; Atlassian does not show it again.
2. On the last page of the introduction, tap **Connect to Jira**.
3. Enter your site (`https://your-site.atlassian.net`), the email on your
   Atlassian account, and the token.
4. Check the site address before sending your token. Make sure your organisation allows third-party apps. The Terms of use and Privacy policy links appear above Connect. By connecting to Jira, you agree to the Terms of use. Tap **Connect**. The app checks the details with Jira before saving them.

The bottom of the sign-in form links to the
[terms of use](https://ptix.sume.uk/terms/) and
[privacy policy](https://ptix.sume.uk/privacy/).

You stay signed in until you sign out. Settings shows the HTTPS site without a path or trailing slash. Enter a host without login details. Switching site or email clears local account data including drafts, pins and saved tickets. Changing only capitalisation or a trailing slash keeps them. If Jira rejects a comment, the draft remains. If delivery is uncertain, check the thread before resending.

## My Tickets

Lists unfinished tickets assigned to you, ordered by due date. The heading
shows how many are open and overdue.

- **Search my tickets** looks at the key, summary, labels and description of all unfinished tickets assigned to you. Searching or applying a filter loads remaining pages automatically. If the search is incomplete, tap Load more tickets to retry.
- **Overdue**, **Project**, **Status** and **Priority** narrow the list.
  **Clear all** removes every filter.
- Pull down to refresh.
- Tickets load 50 at a time. Tap **Load more tickets** for the next page. A
  `+` after a count means there are more to load.

## Inbox

### Choose which notifications to see

Inbox opens on Notifications. Tap the view name to switch. This feed refreshes in the app. It does not send Android push alerts. The feed uses the last seven days of activity returned for tickets assigned to you or reported by you. On other tickets, only direct @mentions in returned comments and descriptions appear. Some comments may be missing. Description mentions use the latest available description edit time or the ticket creation time. Pull down or tap Refresh inbox to check again. Check next 50 tickets scans another page. Jira can omit older comments or changes from search results.

Tap a notification to open its ticket and mark it read. Use the dot to mark it read or unread without opening it. All and Unread switch the list. The Inbox badge counts unread items in the loaded feed. A + means more pages are available. Busy tickets may omit older comments and changes. Editing a description that mentions you can make it appear again. Mark all read covers loaded notifications matching your preferences. Read states stay on this phone and do not change the Jira bell.

Use Notification preferences (sliders) to choose mentions in descriptions and comments, assignments, comments, status, due date, priority, attachments and labels. A comment mentioning you counts as a mention. Automation and My own activity are off by default. Turn them on to include matching activity from apps or yourself. Tap Apply to save or Reset then Apply to restore defaults.

### Filter tickets and set a deadline

Updated lists assigned tickets. Reported by me hides completed tickets by default. In either view, tap Filters for project, status, priority, update period and Include completed. Updated also offers Change type and Reported by me offers Assignee. Options come from loaded tickets. Tap Load more tickets for more choices. Apply saves each view separately. Reset then Apply clears its filters.

Due by shows unfinished assigned tickets. Tap Deadline to choose Overdue, Today, Tomorrow, Next 3 days, Next 7 days, This week (through Sunday), This month or Custom date. Ranges include today through the chosen deadline. Include overdue adds earlier dates. Apply saves your choice. Reset then Apply returns to Today. Signing out clears inbox preferences and read states.

Mentions checks descriptions and the comments Jira returns for tickets updated in the last seven days. Tap Check next 50 tickets even if a page has no matches. Older comments can be missing. This is a manual check, with no background alerts.

### Pin a ticket or read it offline

For Pinned, open the Ticket menu (⋮) on a ticket and choose Pin to inbox or Unpin from inbox. Up to 50 ticket keys are saved on this phone until sign-out. Sample pins stay in memory.

In Inbox, choose Recent to read up to 20 saved live tickets even after restarting offline. The phone keeps up to 2 MB in total and skips tickets over 512 KB. Saved copy shows the time of the last successful fetch. Details may be stale or incomplete. Custom fields, attachments and live results need a connection. Editing controls are disabled on saved copies. Tap Refresh to reconnect before editing or posting. Signing in again to the same account after a token expires keeps saved copies. Sign out to erase copies, pins and drafts. Sample data stays in memory.

## A ticket

Tap a ticket in My Tickets, Inbox or Search to open it. The copy button in the top bar copies its key. On live tickets, open Ticket menu (⋮) for Copy link, Share ticket or Open in Jira. Sharing sends the link to the app you choose. Tap a ticket link in a description or comment to open it here. From another app, share a ticket link to Pocket Tickets or paste it into Search. Use one HTTPS ticket link from your connected site. If Android offers Open supported links in the app settings, enable it for direct opening of Atlassian Cloud /browse/ links. Android may still open your browser.
Press **Back** to fold the ticket back into its card before the list refreshes.
Android's **Remove animations** setting skips this effect.

### Change status

Tap the status and choose where to move the ticket.

- A move that closes the ticket asks you to confirm.
- If Jira requires a resolution, you are asked to pick one.
- If Jira requires any other field, the app cannot fill it in and offers
  **Open in Jira**.
- **Undo** appears when the workflow allows a direct move back.

### Change assignee

Tap the assignee in **People** and choose who should have the ticket, or
**Unassigned**. Search narrows the list to people Jira says can be assigned
that ticket. **Undo** puts it back. If you do not have permission to assign
tickets, Jira's message is shown and nothing changes. The reporter cannot be
changed from the app.

### Change priority

Tap the priority and choose a new one from the menu, as you do with the
status. Only the priorities Jira allows for that ticket are listed. **Undo**
puts it back. If Jira does not let you edit the priority of a ticket, it is
shown as plain text with no menu.

### Change the due date

**Due date** is always shown (a single line when none is set). Tap it to pick a date, which can be in the past,
or tap the cross to clear it. **Undo** puts it back.

### Add or remove labels

**Labels** is always shown (a single line when there are none). Tap **Add label** and type one (labels cannot
contain spaces, so a space you type becomes a hyphen). Labels that already
exist in your Jira, starting with what you type, are suggested; tap one to use
it. A label the ticket already has cannot be added twice. Suggestions cover the whole site, not
just the project. Tap the cross on a label to remove it. **Undo** reverses
either.

### Write a comment

Tap **Comment** to jump to the comment box. The button shrinks as you scroll and disappears when the comment box is in view. Tap the box to show formatting and the send arrow. Tap outside an empty box to hide the tools. A draft keeps them visible. Comments appear newest first.

To write a longer reply, tap Write in full screen (diagonal arrows) at the right of the comment box. The ticket key and Post stay at the top. The paperclip and formatting tools sit above the keyboard. Tap Return to ticket or use Back after closing the keyboard to continue inline. Switching views keeps your text, formatting, mentions and selected files without posting.

Select text or turn on Bold, Italic, Underline or Inline code before typing. Bulleted list toggles a bullet at the start of the current line. To start another item, press Enter and tap the list button again.

### Attach a file to a comment

Files placed inside a picked mention or bullet prefix move before it to keep it intact. Put the cursor where a file should appear and tap the paperclip in the composer. Tap a selected file to move it to the current cursor position or use Remove file to drop it. Each file can be up to 10 MB, with up to 20 MB pending across drafts. Reselect files after restarting. Comment text, formatting and mentions survive a restart.

For a live ticket with files selected, tap the send arrow (Post in full screen), then Upload and post. Files upload to the ticket first and can be visible to people with ticket access even if the comment fails. The app tries to place each file between text blocks. If Jira cannot embed it, the comment includes a named link. Already uploaded files can be reused on retry within this session. Remove from comment keeps the ticket attachment.

### Edit or delete a comment

On your own comments open Comment actions (⋮). Edit comment opens a full-screen editor. Select text to change bold, italic, underline or inline code using the bottom toolbar. Mentions and files stay in place. Tap Save changes, or close and choose Keep editing or Discard. Delete comment asks for confirmation and leaves files on the ticket. Jira permissions apply.

### Read a thread and recover drafts

Ticket detail fetches missing comment pages automatically. If the number shown is less than the total, pull down to retry.

Each comment is its own block, with who wrote it and how long ago ("3 days
ago") above the text. Tap that line to see the exact date and time. Long
comments fold after a few lines: tap **Show more** to read the rest and
**Show less** to fold it again. When two or more are long, **Expand all** at
the top of the comments opens them all, and **Collapse all** folds them. Comments from apps and automation, such as
Automation for Jira, are quieter and fold sooner, so they do not bury what
people wrote.

To mention someone, type `@`. People already on the ticket are suggested;
keep typing to search for others who can see it. Only names you pick from the
suggestions notify anyone.

Unposted live comments and selected mentions are saved on this phone as you type. If saving fails, keep your own copy. The app never posts automatically. If you see Send again?, check Jira for the original comment before confirming or tap Cancel. Empty the comment box to discard a draft.

If posting times out, the comment may still have arrived. Reopen the ticket
before sending it again.

### Subtasks

Subtasks show whether each is done. Tick one to move it to a done status in
Jira, or untick it to move it back to To Do. If the subtask's workflow needs
more than the app can fill in, it says so and you finish the move in Jira.

### Linked issues

Tickets linked to this one are listed with how they relate, such as "blocks"
or "is blocked by", plus their status. Tap one to open it. Like any section,
it can be hidden or moved with **Customise fields**.

### Attachments

Attachments shows four files at a time. Use Previous attachments and Next attachments to page through them. On your own uploads, choose Attachment actions (⋮) and Upload corrected file to add a separate copy. Delete attachment removes the original for everyone after confirmation. Existing references may break. Under Attachments, tap Attach file and choose a screenshot, photo or document up to 10 MB. Check the ticket key, filename and size, then tap Upload or Cancel. Anyone who can see the ticket may see the file. Jira may set a smaller limit or restrict uploads. If the picker cannot read a file, choose another. If the connection drops, check Attachments before trying again. In sample mode, Add to sample lists the name and size for this session without uploading.

- Pictures open full screen with pinch to zoom, and can be shared or opened
  in another app.
- Other files open in an app on your phone. Files over 30 MB must be opened
  in Jira.
- Sample attachments have nothing to open.

### Choose which fields show

Tap **Customise fields** in the top bar. You can switch fields off, drag them
into a new order, search them, sort them A–Z or reset the order. The choice
applies to every ticket and is saved on your phone.

The first time you open a long ticket, a card offers to choose fields for you.
Tap **Choose fields** to open the same list, or **Not now** to leave it. It
does not come back until you sign out.

Custom fields appear when they have a value and are rich text, one of Jira's
standard types (text, number, date, choice, user, group, version, project,
labels, URL, team), or a field from Jira Software, Service Management or a
Marketplace app that holds a plain value, such as sprint, epic link, request
type or organisations. Complex fields, such as SLA timers and the Development
panel, do not appear.

## Search

Searches all tickets you can see, not only yours.

- Type words, a label, or a ticket key such as `WEB-142`. From two characters,
  results appear as you pause, and recent searches that match are offered
  above them.
- A number alone, such as `142`, looks for that ticket in projects whose
  tickets the app has already loaded since it started.
- Pressing Search on the keyboard with an empty box lists tickets assigned to
  you, including finished ones.
- Choose **JQL** to write a query. The box grows to show a long query, the
  keyboard's autocorrect is switched off, and it runs when you tap **Search**.
  If Jira cannot read the query, its reason appears under the box.
- The bulb button under the box has example queries, which fill the box for you
  to change or run, and **JQL help**, which opens Atlassian's guide.
- Sample data cannot run JQL, so there **JQL** is greyed out.

The last six searches are listed under **Recent**. A search joins them when you
submit it or open one of its results. Tap one to run it, or tap its arrow to
put it in the box and change it first.

The search box scrolls away as you read down the results, leaving more room.

### Saved filters

These are Jira's own filters, so what you star or save also shows on the web.

- Up to five **Starred filters** sit above Recent, by name. If you have more, Showing 5 of N gives the total. Tap one to run it.
  Its JQL appears in the search box, to read or change. Closing the filter
  returns the box to how it was.
- **All filters** lists every filter you are allowed to see, starred ones
  first, and finds them by name.
- Tap the star on any filter to star or unstar it.
- After a search that finds tickets, **Save filter** keeps it under a name you choose and stars
  it. Who else can see it follows your default sharing setting in Jira.
- Renaming, editing and deleting filters is done in Jira on the web.

Sample data has a few made-up filters. Ones you save there last until you
close the app.

## Settings

Tap **Help & Support** to open the [online help page](https://ptix.sume.uk/help/) in your browser.

- **Account** shows your site and email, and whether Jira still accepts your
  token. If Jira cannot be reached, tap **Retry**.
- **Try sample tickets** switches to sample tickets until you close the app or
  tap **Back to your Jira**. If you have not signed in, the button reads
  **Connect your Jira**.
- **Sign out** removes your details from the phone. See
  [Data and security](security.md#signing-out). With no saved token it reads
  **Leave sample data**.
- **Theme** is System (the default), Light or Dark. On Android 12 and newer
  the colours follow your phone's wallpaper and colour style.
- **About** links to Help & Support, your API tokens, the terms of use, the privacy
  policy and the open source licences, and can replay the introduction.

## What text formatting shows

In descriptions and comments, a Jira search link on its own line shows matching tickets from your connected site. Swipe sideways to see Key, Summary and Status. Tap a row to open the ticket, Show more tickets for the next rows or Refresh results to run the search again. Open in Jira opens the original search in your browser. An empty table means no tickets matched. If loading fails, try refreshing.

Links, mentions, lists, tables, code blocks, pictures and files appear in
place. So do bold, italic, underlined and struck-through words, inline code,
headings, quotes, rules, dates and info, note, success, warning and error
panels. Text colours, highlights, sub- and superscript and side-by-side columns
are not kept: that text shows as plain text, one section after another.

## If something goes wrong

| What you see | What to do |
| --- | --- |
| Too many notifications | Open Inbox → Notifications → Notification preferences. Leave Mentions on, turn off the other event types and tap Apply. My own activity and Automation also affect mentions. |
| An @mention is missing | Refresh Inbox and tap Check next 50 tickets. Check that the author picked you from Jira’s suggestions. A typed name alone does not count. Older comments may be missing from search results. |
| A file appears as a link | Open the named link or check Attachments on the ticket. The upload may have succeeded even when Jira could not display the file inline. Check before uploading again. |
| I cannot change a comment or file | Refresh the live ticket and look for ⋮ on your own comment or upload. Jira permissions apply. To replace a file, upload the corrected copy and check it before deleting the original. |
| "Sign-in failed (401/403)" | Check the email and token. Create a new token if unsure. |
| "Could not reach Jira (404)" or similar | Check the site address. |
| "Jira no longer accepts your API token" | The token was revoked or has expired. Tap **Sign in again**. |
| "Cannot reach Jira" | Check your connection. |
| "Jira sent an unreadable reply" | Often a Wi-Fi sign-in page. Check the connection and site address. |
| "[… : see Attachments]" in a description | The app could not tell which file belongs there. Open it from Attachments. |

## Reporting a problem

Found a security issue? [Report it privately on GitHub](https://github.com/sm32d/pocket-tickets/security/advisories/new).
For other bugs or feature requests, [open a public issue](https://github.com/sm32d/pocket-tickets/issues).
Leave API tokens, email addresses, Jira site URLs and real ticket data out of all reports.
