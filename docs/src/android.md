# Android integration

The only native code is
`android/app/src/main/kotlin/uk/sume/pockettickets/MainActivity.kt`. It
answers two method channels.

## `jira_mobile/theme`

| Method | Returns |
| --- | --- |
| `accentColor` | The wallpaper accent as ARGB, or null before Android 12 |

Called from `wallpaperColor()` in `lib/theme.dart`, at startup and whenever
the app returns to the foreground.

## `jira_mobile/files`

| Method | Arguments | Result |
| --- | --- | --- |
| `open` | `id`, `name`, `mimeType`, `bytes` | `true` if an app opened it |
| `share` | `id`, `name`, `mimeType`, `bytes` | Opens the share sheet |
| `openUrl` | `url` | `true` if opened; only `http`, `https` and `mailto` |
| `clear` | none | Deletes cached attachment copies |

Wrapped by `lib/services/device_files.dart`, which returns `false` rather
than throwing when a call fails or there is no native side, as in tests.

## File safety

File names come from Jira, so only the last path segment of `id` and `name` is
used, and the final path must be inside `cache/attachments`. Other apps get
read access to one file through a `FileProvider` with authority
`<applicationId>.files`; its paths are in `res/xml/file_paths.xml`.
