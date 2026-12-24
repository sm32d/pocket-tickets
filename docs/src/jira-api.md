# Jira API usage

All requests are made in `lib/services/jira_api_service.dart`, to
`https://<site>/rest/api/3`. Anything typed after the host name is dropped,
and the scheme is always HTTPS.

Authentication is `Authorization: Basic base64(email:token)`. The token has
your permissions.

## Endpoints

| Method and path | Used for |
| --- | --- |
| `GET /myself` | Checking the credentials |
| `GET /search/jql` | My Tickets and Search, 50 per page, with `nextPageToken`. Word searches are also sent while typing, 350 ms after it stops, from two characters |
| `GET /filter/favourite` | Starred filters on the Search tab |
| `GET /filter/search?expand=jql,owner,favourite` | All filters, 50 per page (`startAt`), by name (`filterName`, `isSubstringMatch`) |
| `POST /filter` | Saving a search as a filter (`name`, `jql`), then starred |
| `PUT` / `DELETE /filter/{id}/favourite` | Starring and unstarring |
| `GET /issue/{key}?fields=*all&expand=names,schema,renderedFields` | One ticket, including custom fields and linked issues (`issuelinks`) |
| `GET /issue/{key}/transitions` | Available status moves (`expand=transitions.fields` for required fields) |
| `POST /issue/{key}/transitions` | Changing status by the selected transition ID, with a resolution if required. Also ticking a subtask: the subtask moves to a done status, or to To Do when unticked |
| `GET /user/assignable/search` | People a ticket can be assigned to (`issueKey`, `query`) |
| `PUT /issue/{key}/assignee` | Changing the assignee; `accountId` null unassigns |
| `GET /jql/autocompletedata/suggestions` | Existing labels starting with what is typed (`fieldName=labels`, `fieldValue`); site-wide |
| `GET /issue/{key}/editmeta` | The priorities a ticket allows (`fields.priority.allowedValues`), read with the ticket; if it fails or lists none, priority shows as text |
| `PUT /issue/{key}` | Changing priority (`fields.priority.id`) and due date (`fields.duedate`, `yyyy-MM-dd` or null), and adding or removing one label (`update.labels`) |
| `GET /issue/{key}/comment` | When the embedded thread is partial, request up to 100 at a time from startAt zero in creation order, with renderedBody. Advance by the actual number returned. |
| `POST /issue/{key}/comment` | Adding a comment as ADF |
| `GET /user/viewissue/search` | People to mention |
| `PUT` or `DELETE /issue/{key}/comment/{id}` | Correct text in an existing ADF document or delete an own comment |
| `DELETE /attachment/{id}` | Delete an own attachment |
| `GET /attachment/content/{id}?redirect=true` | Inspect a redirect for a media UUID without following it. Use a link if unavailable. |
| `GET /attachment/content/{id}?redirect=false` | Downloading a file |
| `GET /attachment/thumbnail/{id}?redirect=false` | Picture previews |

A comment's author carries `accountType`. `app` marks an app or automation
account, which the app shows more quietly and leaves out of assignee and
mention suggestions. It comes with the comment, so there is no extra request.

## Queries the app builds

My Tickets:

```
assignee = currentUser() AND statusCategory != Done ORDER BY due ASC, updated DESC
```

If it returns nothing, the app also calls `/myself`, because a dead token can
produce an empty result rather than an error.

Text search combines a whole-word clause, a wildcard clause for partly typed
words and, for a single term, a label match:

```
text ~ "sign in" OR text ~ "sign* in*" ORDER BY updated DESC
```

A ticket key, or a number tried against known project keys, is looked up
separately with `key = "..."`.

## Timeouts

20 seconds for ordinary requests and 90 for attachments. A timed-out `POST`
may have succeeded, and the message says so.

Opening a description or comment with a standalone HTTPS search link on the connected Jira origin runs its JQL through the existing paged search. Numeric saved filter IDs become `filter = ID`. Other origins remain ordinary links.

Upload one attachment via POST /rest/api/3/issue/{key}/attachments with multipart field file and X-Atlassian-Token set to no-check. Redirects and automatic retries are disabled.

Inbox uses paged JQL for assignee, due date, reporter and pinned keys. Mentions gets the account ID from /myself and matches ADF mention nodes in descriptions and returned comments for updated >= -7d, 50 tickets per request.

Notifications resolves the current account with /myself. Paged /search/jql requests use expand=changelog for Notifications and Updated. Notifications queries updated >= -7d across visible tickets. Local account ID checks keep all events for assigned or reported tickets and only ADF mentions elsewhere. Description mentions use a stable per-ticket ID and the latest returned description edit or creation time. Only returned history, comments and attachment metadata contribute. No native notification API is called. Due by sends inclusive date bounds from the phone calendar.

Updated and Reported by me add `statusCategory != Done` for open tickets and `updated >= -Xd` for a selected period. Assignee names and change types are filtered locally.

If text search times out or returns a temporary server error, Search keeps successful key matches. Authentication errors still require sign-in. A 403 or 404 when refreshing a result removes that row.
