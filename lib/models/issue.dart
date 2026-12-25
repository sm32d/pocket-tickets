/// Models for Jira Cloud REST API v3.
///
/// Parsing is defensive on purpose: real Jira instances vary in which
/// fields are present, and description comes back as Atlassian Document
/// Format (ADF), not plain text.
library;

import 'package:intl/intl.dart';

/// A person in Jira. [unassigned] stands in where there is nobody.
class JiraUser {
  final String accountId;
  final String displayName;
  final String? emailAddress;

  /// An app or automation account, not a person. Jira says so in
  /// `accountType`.
  final bool isApp;

  const JiraUser({
    required this.accountId,
    required this.displayName,
    this.emailAddress,
    this.isApp = false,
  });

  factory JiraUser.fromJson(Map<String, dynamic> json) {
    return JiraUser(
      accountId: json['accountId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Unassigned',
      emailAddress: json['emailAddress'] as String?,
      isApp: json['accountType'] == 'app',
    );
  }

  /// First letters of the first and last name. A bracketed suffix such as
  /// "(Vendor)" is not part of the name.
  String get initials {
    final parts = displayName
        .replaceAll(RegExp(r'[(\[{][^)\]}]*[)\]}]?'), ' ')
        .split(RegExp(r'\s+'))
        .where(RegExp(r'^[\p{L}\p{N}]', unicode: true).hasMatch)
        .toList();
    if (parts.isEmpty) return '?';
    final last = parts.length == 1 ? '' : parts.last[0];
    return (parts.first[0] + last).toUpperCase();
  }

  static const unassigned = JiraUser(accountId: '', displayName: 'Unassigned');
}

/// One comment on a ticket, with its body already flattened by [extractText].
class IssueComment {
  final String id;
  final JiraUser author;
  final String body;
  final Map<String, dynamic>? document;
  final DateTime created;

  const IssueComment({
    required this.id,
    required this.author,
    required this.body,
    this.document,
    required this.created,
  });

  /// [html] is Jira's rendered copy of the body, if the fetch asked for it.
  factory IssueComment.fromJson(Map<String, dynamic> json, [Object? html]) {
    return IssueComment(
      id: json['id']?.toString() ?? '',
      author: json['author'] is Map<String, dynamic>
          ? JiraUser.fromJson(json['author'] as Map<String, dynamic>)
          : JiraUser.unassigned,
      document: json['body'] is Map<String, dynamic> ? json['body'] : null,
      body: _withFiles(extractText(json['body']), html),
      created:
          DateTime.tryParse(json['created'] as String? ?? '') ?? DateTime.now(),
    );
  }

  IssueComment copyWith({String? body}) {
    return IssueComment(
        id: id, author: author, body: body ?? this.body, created: created);
  }
}

/// A child ticket, reduced to what the parent lists.
class Subtask {
  final String key;
  final String summary;
  final bool done;

  const Subtask({required this.key, required this.summary, required this.done});

  factory Subtask.fromJson(Map<String, dynamic> json) {
    final fields = json['fields'] as Map<String, dynamic>? ?? {};
    final status = fields['status'] as Map<String, dynamic>?;
    final category = status?['statusCategory'] as Map<String, dynamic>?;
    return Subtask(
      key: json['key'] as String? ?? '',
      summary: fields['summary'] as String? ?? '',
      done: category?['key'] == 'done',
    );
  }

  Subtask copyWith({bool? done}) {
    return Subtask(key: key, summary: summary, done: done ?? this.done);
  }
}

/// Another ticket this one is linked to, reduced to what the parent lists.
/// [relation] reads from this ticket's side, such as "blocks".
class IssueLink {
  final String key;
  final String summary;
  final String relation;
  final String status;
  final String statusCategory; // 'new' | 'indeterminate' | 'done'

  const IssueLink({
    required this.key,
    required this.summary,
    required this.relation,
    required this.status,
    required this.statusCategory,
  });

  /// Null where Jira sent a link with no ticket on the far end.
  static IssueLink? tryParse(Map<String, dynamic> json) {
    final outward = json['outwardIssue'];
    final inward = json['inwardIssue'];
    final other = outward is Map<String, dynamic>
        ? outward
        : inward is Map<String, dynamic>
            ? inward
            : null;
    if (other == null) return null;
    final type = json['type'] as Map<String, dynamic>? ?? {};
    final words =
        outward is Map<String, dynamic> ? type['outward'] : type['inward'];
    final fields = other['fields'] as Map<String, dynamic>? ?? {};
    final status = fields['status'] as Map<String, dynamic>?;
    final category = status?['statusCategory'] as Map<String, dynamic>?;
    return IssueLink(
      key: other['key'] as String? ?? '',
      summary: fields['summary'] as String? ?? '',
      relation: (words ?? type['name'] ?? 'relates to').toString(),
      status: status?['name'] as String? ?? '',
      statusCategory: category?['key'] as String? ?? 'new',
    );
  }

  bool get isDone => statusCategory == 'done';
}

/// A file on a ticket. Holds details only; the bytes are fetched on demand.
class Attachment {
  final String id;
  final String filename;
  final int sizeBytes;
  final String? mimeType;
  final String authorId;
  final int? width, height;
  bool get inlineImage => isImage && width != null && height != null;

  const Attachment({
    required this.id,
    required this.filename,
    required this.sizeBytes,
    this.mimeType,
    this.authorId = '',
    this.width,
    this.height,
  });

  factory Attachment.fromJson(Map<String, dynamic> json) {
    return Attachment(
      id: json['id']?.toString() ?? '',
      filename: json['filename'] as String? ?? 'attachment',
      sizeBytes: json['size'] as int? ?? 0,
      authorId: json['author']?['accountId'] ?? '',
      mimeType: json['mimeType'] as String?,
    );
  }

  /// Formats the app can draw itself. Others open in another app.
  bool get isImage => const {
        'image/png',
        'image/jpeg',
        'image/gif',
        'image/webp',
        'image/bmp',
      }.contains(mimeType);

  String get sizeLabel {
    if (sizeBytes >= 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (sizeBytes >= 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '$sizeBytes B';
  }
}

/// A filled-in custom field, by its name on the site and its text.
class CustomField {
  final String name;
  final String text;

  const CustomField(this.name, this.text);
}

/// Standard Jira custom field types that hold something a person typed or
/// picked. Other types (ranking, app internals) are mostly noise.
const _readableTypes = {
  'textfield',
  'textarea',
  'url',
  'float',
  'datepicker',
  'datetime',
  'select',
  'radiobuttons',
  'multiselect',
  'multicheckboxes',
  'cascadingselect',
  'labels',
  'userpicker',
  'multiuserpicker',
  'grouppicker',
  'multigrouppicker',
  'version',
  'multiversion',
  'project',
  'atlassian-team',
};

String _customFieldText(dynamic value, dynamic schema) {
  if (value == null) return '';
  // Rich text is always worth showing, whichever app added the field.
  if (value is Map && value['type'] == 'doc') return extractText(value);
  final custom = schema is Map ? schema['custom']?.toString() ?? '' : '';
  const prefix = 'com.atlassian.jira.plugin.system.customfieldtypes:';
  // Types from Jira Software, Service Management and Marketplace apps are
  // not known one by one, so they show by their value where it is plain.
  if (custom.isNotEmpty && !custom.startsWith(prefix)) {
    return _appFieldText(value, custom);
  }
  if (!custom.startsWith(prefix) ||
      !_readableTypes.contains(custom.substring(prefix.length))) {
    return '';
  }
  // Dates arrive as ISO 8601; show them in the phone's own time zone.
  final type = custom.substring(prefix.length);
  if (type == 'datetime' || type == 'datepicker') {
    final date = DateTime.tryParse(value.toString());
    if (date != null) {
      return type == 'datetime'
          ? DateFormat('d MMM yyyy, HH:mm').format(date.toLocal())
          : DateFormat('d MMM yyyy').format(date);
    }
  }
  return _plainValue(value);
}

/// A field added by an app: its value as text, or nothing where it would
/// be noise, such as ranking keys, internal records and long dumps.
String _appFieldText(dynamic value, String type) {
  if (value is bool || type.toLowerCase().contains('rank')) return '';
  final text = _plainValue(value).trim();
  if (text.isEmpty || text.length > 300) return '';
  return text.startsWith('{') || text.startsWith('[') ? '' : text;
}

String _plainValue(dynamic value) {
  if (value is List) {
    return value.map(_plainValue).where((t) => t.isNotEmpty).join(', ');
  }
  if (value is Map) {
    final label = value['value'] ??
        value['displayName'] ??
        value['name'] ??
        // A Service Management request type sits one level down.
        (value['requestType'] is Map ? value['requestType']['name'] : null);
    final child = value['child'];
    return [if (label != null) '$label', if (child != null) _plainValue(child)]
        .join(' / ');
  }
  return value?.toString() ?? '';
}

/// A ticket. Search results carry no [customFields].
class Issue {
  final String id;
  final String key;
  final String summary;
  final String description;
  final String status;
  final String statusCategory; // 'new' | 'indeterminate' | 'done'
  final String priority;
  final String issueType;
  final String projectKey;
  final JiraUser assignee;
  final JiraUser reporter;
  final DateTime? dueDate;
  final DateTime created;
  final DateTime updated;
  final List<String> labels;
  final List<IssueComment> comments;
  final int commentStart;
  final int? reportedComments;
  int get commentCount =>
      (reportedComments ?? 0) > commentStart + comments.length
          ? reportedComments!
          : commentStart + comments.length;
  bool get incompleteComments =>
      commentStart > 0 || commentCount > comments.length;
  final List<Subtask> subtasks;
  final List<Attachment> attachments;

  /// Tickets linked to this one. Only a single-issue fetch provides these.
  final List<IssueLink> links;

  /// Filled-in custom fields. Only a single-issue fetch (with
  /// `expand=names,schema`) provides these.
  final List<CustomField> customFields;

  // Mock-only: whether this issue is sample data. Always true for
  // sample_issues.dart, false for anything parsed from the real API.
  final bool isSample;

  const Issue({
    required this.id,
    required this.key,
    required this.summary,
    required this.description,
    required this.status,
    required this.statusCategory,
    required this.priority,
    required this.issueType,
    required this.projectKey,
    required this.assignee,
    required this.reporter,
    required this.dueDate,
    required this.created,
    required this.updated,
    required this.labels,
    required this.comments,
    this.commentStart = 0,
    this.reportedComments,
    required this.subtasks,
    required this.attachments,
    this.links = const [],
    this.customFields = const [],
    this.isSample = false,
  });

  factory Issue.fromJson(Map<String, dynamic> json) {
    final fields = json['fields'] as Map<String, dynamic>? ?? {};
    final statusJson = fields['status'] as Map<String, dynamic>?;
    final statusCategory =
        statusJson?['statusCategory'] as Map<String, dynamic>?;
    final priorityJson = fields['priority'] as Map<String, dynamic>?;
    final issueTypeJson = fields['issuetype'] as Map<String, dynamic>?;
    final projectJson = fields['project'] as Map<String, dynamic>?;

    final commentJson = fields['comment'] as Map<String, dynamic>?;
    final commentList = commentJson?['comments'] as List<dynamic>? ?? [];
    final subtaskList = fields['subtasks'] as List<dynamic>? ?? [];
    final attachmentList = fields['attachment'] as List<dynamic>? ?? [];

    // Custom field ids, names and types differ on every Jira site, so
    // they are discovered from `names` and `schema` on each fetch.
    final names = json['names'] as Map<String, dynamic>? ?? {};
    final schema = json['schema'] as Map<String, dynamic>? ?? {};
    final customFields = <CustomField>[];
    for (final entry in names.entries) {
      if (!entry.key.startsWith('customfield_')) continue;
      final text = _withFiles(
        _customFieldText(fields[entry.key], schema[entry.key]),
        (json['renderedFields'] as Map?)?[entry.key],
      );
      if (text.isNotEmpty) {
        customFields.add(CustomField(entry.value.toString(), text));
      }
    }

    // Rendered copies say which file each picture in the text is.
    final rendered = json['renderedFields'] as Map<String, dynamic>? ?? {};
    final renderedComments = {
      for (final c in (rendered['comment'] as Map?)?['comments'] as List? ?? [])
        if (c is Map) c['id']?.toString(): c['body'],
    };

    return Issue(
      customFields: customFields,
      id: json['id']?.toString() ?? '',
      key: json['key'] as String? ?? '',
      summary: fields['summary'] as String? ?? '',
      description: _withFiles(
        extractText(fields['description']),
        rendered['description'],
      ),
      status: statusJson?['name'] as String? ?? 'To Do',
      statusCategory: statusCategory?['key'] as String? ?? 'new',
      priority: priorityJson?['name'] as String? ?? 'Medium',
      issueType: issueTypeJson?['name'] as String? ?? 'Task',
      projectKey: projectJson?['key'] as String? ?? '',
      assignee: fields['assignee'] is Map<String, dynamic>
          ? JiraUser.fromJson(fields['assignee'] as Map<String, dynamic>)
          : JiraUser.unassigned,
      reporter: fields['reporter'] is Map<String, dynamic>
          ? JiraUser.fromJson(fields['reporter'] as Map<String, dynamic>)
          : JiraUser.unassigned,
      dueDate: fields['duedate'] is String
          ? DateTime.tryParse(fields['duedate'] as String)
          : null,
      created: DateTime.tryParse(fields['created'] as String? ?? '') ??
          DateTime.now(),
      updated: DateTime.tryParse(fields['updated'] as String? ?? '') ??
          DateTime.now(),
      labels: (fields['labels'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      commentStart: commentJson?['startAt'] as int? ?? 0,
      reportedComments: commentJson?['total'] as int?,
      comments: commentList
          .whereType<Map<String, dynamic>>()
          .map(
            (c) => IssueComment.fromJson(
                c, renderedComments[c['id']?.toString()] ?? c['renderedBody']),
          )
          .toList(),
      subtasks: subtaskList
          .whereType<Map<String, dynamic>>()
          .map(Subtask.fromJson)
          .toList(),
      attachments: attachmentList
          .whereType<Map<String, dynamic>>()
          .map(Attachment.fromJson)
          .toList(),
      links: (fields['issuelinks'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(IssueLink.tryParse)
          .whereType<IssueLink>()
          .where((link) => link.key.isNotEmpty)
          .toList(),
    );
  }

  bool get isDone => statusCategory == 'done';

  bool get isOverdue {
    if (dueDate == null || isDone) return false;
    final today = DateTime.now();
    final due = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    final now = DateTime(today.year, today.month, today.day);
    return due.isBefore(now);
  }

  bool get isDueSoon {
    if (dueDate == null || isDone || isOverdue) return false;
    final today = DateTime.now();
    final due = dueDate!;
    return DateTime.utc(due.year, due.month, due.day)
            .difference(DateTime.utc(today.year, today.month, today.day))
            .inDays <=
        3;
  }

  Issue copyWith({
    String? status,
    String? statusCategory,
    String? priority,
    JiraUser? assignee,
    List<String>? labels,
    DateTime? dueDate,
    bool clearDueDate = false,
    List<IssueComment>? comments,
    List<Attachment>? attachments,
    List<Subtask>? subtasks,
  }) {
    return Issue(
      id: id,
      key: key,
      summary: summary,
      description: description,
      status: status ?? this.status,
      statusCategory: statusCategory ?? this.statusCategory,
      priority: priority ?? this.priority,
      issueType: issueType,
      projectKey: projectKey,
      assignee: assignee ?? this.assignee,
      reporter: reporter,
      dueDate: clearDueDate ? null : dueDate ?? this.dueDate,
      created: created,
      updated: updated,
      labels: labels ?? this.labels,
      commentStart: commentStart,
      reportedComments: comments == null
          ? reportedComments
          : commentCount + comments.length - this.comments.length,
      comments: comments ?? this.comments,
      subtasks: subtasks ?? this.subtasks,
      attachments: attachments ?? this.attachments,
      links: links,
      customFields: customFields,
      isSample: isSample,
    );
  }
}

/// Mark where a code block begins and ends in extracted text. These are
/// private-use characters, so they cannot clash with anything typed.
const codeStart = '\u{E000}';
const codeEnd = '\u{E001}';

/// Likewise for a picture or file placed in the text; its name goes between.
const mediaStart = '\u{E002}';
const mediaEnd = '\u{E003}';

/// Put before an attachment id, where the file is known by id, not name.
const mediaById = '\u{E004}';

/// A link is its words, then where it goes.
const linkStart = '\u{E005}';
const linkSplit = '\u{E006}';
const linkEnd = '\u{E007}';

/// A table, with its rows and the cells within each row.
const tableStart = '\u{E008}';
const tableEnd = '\u{E009}';
const rowBreak = '\u{E00A}';
const cellBreak = '\u{E00B}';

/// Someone mentioned; their '@Name' goes between.
const mentionStart = '\u{E00C}';
const mentionEnd = '\u{E00D}';

/// Styled text. Each pair switches a style on and off around the words.
const boldOn = '\u{E010}';
const boldOff = '\u{E011}';
const italicOn = '\u{E012}';
const italicOff = '\u{E013}';
const strikeOn = '\u{E014}';
const strikeOff = '\u{E015}';
const underlineOn = '\u{E016}';
const underlineOff = '\u{E017}';
const inlineCodeOn = '\u{E018}';
const inlineCodeOff = '\u{E019}';

/// A heading: its level (a digit) follows the start marker.
const headingStart = '\u{E01A}';
const headingEnd = '\u{E01B}';

/// A quotation, set in quieter type.
const quoteStart = '\u{E01C}';
const quoteEnd = '\u{E01D}';

/// A horizontal rule.
const ruleMark = '\u{E01E}';

/// A panel: its kind (one letter, such as `i` for info) follows the start.
const panelStart = '\u{E01F}';
const panelEnd = '\u{E020}';

/// The marks on a piece of text that change how it looks, in the order their
/// markers are written.
const _textMarks = {
  'strong': (boldOn, boldOff),
  'em': (italicOn, italicOff),
  'strike': (strikeOn, strikeOff),
  'underline': (underlineOn, underlineOff),
  'code': (inlineCodeOn, inlineCodeOff),
};

String _styled(Map<String, dynamic> node, String words) {
  final kinds = {
    for (final mark in node['marks'] as List? ?? [])
      if (mark is Map) mark['type'],
  };
  final on = StringBuffer();
  final off = StringBuffer();
  for (final entry in _textMarks.entries) {
    if (kinds.contains(entry.key)) {
      on.write(entry.value.$1);
      off.write(entry.value.$2);
    }
  }
  return '$on$words$off';
}

/// A date node holds milliseconds since the epoch, as text or a number.
String _dateText(Object? timestamp) {
  final millis = int.tryParse('$timestamp');
  if (millis == null) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  return DateFormat('d MMM yyyy').format(date);
}

final _mediaMarker = RegExp('$mediaStart(.*?)$mediaEnd');
final _attachmentLink = RegExp(
  r'/(?:attachment/(?:content|thumbnail)|secure/(?:attachment|thumbnail))/(\d+)',
);

/// Pictures in a body often carry no file name. Jira's rendered HTML links
/// each to its attachment, in the same order; use that when the two agree.
String _withFiles(String text, Object? html) {
  if (html is! String) return text;
  final ids = <String>[];
  for (final match in _attachmentLink.allMatches(html)) {
    // A picture inside a link to itself is one file, not two.
    if (ids.isEmpty || ids.last != match.group(1)) ids.add(match.group(1)!);
  }
  if (ids.length != _mediaMarker.allMatches(text).length) return text;
  var next = 0;
  return text.replaceAllMapped(
    _mediaMarker,
    (_) => '$mediaStart$mediaById${ids[next++]}$mediaEnd',
  );
}

/// Extract plain text from a Jira field that may be a String, an ADF
/// document (Map with nested `content` / `text` nodes), or null.
String extractText(dynamic value) {
  if (value == null) return '';
  if (value is String) return value;
  if (value is Map<String, dynamic>) {
    final buffer = StringBuffer();
    _walkAdf(value, buffer);
    return buffer.toString().trim();
  }
  return value.toString();
}

void _walkAdf(Map<String, dynamic> node, StringBuffer buffer) {
  final type = node['type'];
  // Some nodes keep what they show in `attrs` rather than `text`.
  final attrs = node['attrs'];
  final content = node['content'];
  final children = [
    if (content is List) ...content.whereType<Map<String, dynamic>>(),
  ];

  switch (type) {
    case 'codeBlock':
      buffer.write(codeStart);
      for (final child in children) {
        buffer.write(child['text'] ?? '');
      }
      buffer.write(codeEnd);
      return;
    case 'bulletList':
    case 'orderedList':
    case 'taskList':
      var number = attrs is Map ? attrs['order'] as int? ?? 1 : 1;
      for (final child in children) {
        // A task list nests another directly, not inside an item.
        if (child['type'] == 'taskList') {
          final nested = StringBuffer();
          _walkAdf(child, nested);
          buffer.write('${_indent(nested.toString(), '   ')}\n');
          continue;
        }
        final item = StringBuffer();
        _walkAdf(child, item);
        final state =
            child['attrs'] is Map ? (child['attrs'] as Map)['state'] : null;
        final marker = switch (type) {
          'orderedList' => '${number++}. ',
          'taskList' => state == 'DONE' ? '☑ ' : '☐ ',
          _ => '• ',
        };
        // Later lines of the item sit under its text, not its marker.
        final body = _indent(item.toString(), '   ').trimLeft();
        buffer.write('$marker$body\n');
      }
      return;
    case 'table':
      final rows = [
        for (final row in children)
          [
            for (final cell in (row['content'] as List? ?? [])
                .whereType<Map<String, dynamic>>())
              extractText(cell),
          ].join(cellBreak),
      ];
      buffer.write('$tableStart${rows.join(rowBreak)}$tableEnd');
      return;
    case 'heading':
      final level = attrs is Map ? attrs['level'] : null;
      buffer.write('$headingStart${level is int ? level.clamp(1, 6) : 3}');
      for (final child in children) {
        _walkAdf(child, buffer);
      }
      buffer.write(headingEnd);
      return;
    case 'blockquote':
      buffer.write('$quoteStart${_inner(children)}$quoteEnd');
      return;
    case 'panel':
      final kind = attrs is Map ? '${attrs['panelType'] ?? ''}' : '';
      buffer.write(
        '$panelStart${kind.isEmpty ? 'i' : kind[0]}${_inner(children)}$panelEnd',
      );
      return;
    case 'rule':
      buffer.write(ruleMark);
      return;
  }

  final text = node['text'];
  if (text is String) {
    final link = _linkOf(node);
    buffer.write(
      _styled(
        node,
        link == null ? text : '$linkStart$text$linkSplit$link$linkEnd',
      ),
    );
  }
  switch (type) {
    case 'date':
      if (attrs is Map) buffer.write(_dateText(attrs['timestamp']));
    case 'expand':
    case 'nestedExpand':
      // The title is how the section is told apart, so keep it.
      final title = attrs is Map ? attrs['title'] : null;
      if (title is String && title.isNotEmpty) {
        buffer.write('$boldOn$title$boldOff\n');
      }
    case 'hardBreak':
      buffer.write('\n');
    case 'mention':
      final name = attrs is Map ? attrs['text'] : null;
      if (name != null) buffer.write('$mentionStart$name$mentionEnd');
    case 'status':
      if (attrs is Map) buffer.write(attrs['text'] ?? '');
    case 'emoji':
      if (attrs is Map) buffer.write(attrs['text'] ?? attrs['shortName'] ?? '');
    case 'inlineCard':
    case 'blockCard':
    case 'embedCard':
      if (attrs is Map) {
        final block = node['type'] != 'inlineCard';
        if (block) buffer.write('\n');
        buffer.write(attrs['url'] ?? '');
        if (block) buffer.write('\n');
      }
    case 'media':
    case 'mediaInline':
      final name = attrs is Map ? attrs['alt'] : null;
      buffer.write('$mediaStart${name ?? ''}$mediaEnd\n');
  }
  for (final child in children) {
    _walkAdf(child, buffer);
    switch (child['type']) {
      case 'paragraph':
      case 'heading':
        // Inside a list item, lines stay close together.
        final tight = type == 'listItem' || type == 'taskItem';
        buffer.write(tight ? '\n' : '\n\n');
      case 'codeBlock':
      case 'table':
      case 'blockquote':
      case 'panel':
      case 'rule':
        buffer.write('\n\n');
      case 'bulletList':
      case 'orderedList':
      case 'taskList':
        buffer.write('\n');
    }
  }
}

/// What [children] hold, as one run of text without trailing blank lines.
String _inner(List<Map<String, dynamic>> children) {
  final inner = StringBuffer();
  for (final child in children) {
    _walkAdf(child, inner);
    if (const {'paragraph', 'heading', 'codeBlock', 'table', 'rule'}
        .contains(child['type'])) {
      inner.write('\n\n');
    }
  }
  return inner.toString().trim();
}

/// [text] without blank lines, each line after [pad]. Code is left as typed.
String _indent(String text, String pad) {
  var inCode = false;
  final lines = <String>[];
  for (final line in text.split('\n')) {
    if (!inCode && line.trim().isEmpty) continue;
    lines.add(inCode ? line : '$pad$line');
    if (line.contains(codeStart)) inCode = true;
    if (line.contains(codeEnd)) inCode = false;
  }
  return lines.join('\n');
}

/// Where a piece of text links to, if anywhere.
String? _linkOf(Map<String, dynamic> node) {
  for (final mark in node['marks'] as List? ?? []) {
    if (mark is Map && mark['type'] == 'link' && mark['attrs'] is Map) {
      return (mark['attrs'] as Map)['href']?.toString();
    }
  }
  return null;
}
