import 'issue.dart';

/// A single change observed by this device. Jira's bell has its own state.
class InboxEvent {
  const InboxEvent(this.id, this.issue, this.kind, this.actor, this.action,
      this.preview, this.at);
  final String id, kind, action, preview;
  final Issue issue;
  final JiraUser actor;
  final DateTime at;

  static const kinds = [
    'Mentions',
    'Assignments',
    'Comments',
    'Status',
    'Due date',
    'Priority',
    'Attachments',
    'Labels'
  ];
  static const defaults = [
    'Mentions',
    'Assignments',
    'Comments',
    'Status',
    'Due date'
  ];

  static Iterable<InboxEvent> fromTicket(
      Issue issue, Map<String, dynamic> data, String me) sync* {
    final fields = data['fields'] as Map? ?? {};
    bool mentions(dynamic node) {
      if (node is List) return node.any(mentions);
      if (node is! Map) return false;
      if (node['type'] == 'mention') return node['attrs']?['id'] == me;
      return mentions(node['content']);
    }

    JiraUser actor(dynamic value) => value is Map<String, dynamic>
        ? JiraUser.fromJson(value)
        : const JiraUser(accountId: '', displayName: 'Someone');
    final prefix = issue.id.isEmpty ? issue.key : issue.id;
    for (final raw in (fields['comment']?['comments'] as List? ?? [])
        .whereType<Map<String, dynamic>>()) {
      final comment = IssueComment.fromJson(raw);
      final tagged = mentions(raw['body']);
      final preview = comment.body
          .replaceAll(RegExp('$linkSplit.*?$linkEnd', dotAll: true), '')
          .replaceAll(RegExp('[$headingStart$panelStart].'), '')
          .replaceAll(RegExp('[$cellBreak$rowBreak$ruleMark]'), ' ')
          .replaceAll(RegExp(r'[\uE000-\uF8FF]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      yield InboxEvent(
          '$prefix:c:${comment.id}',
          issue,
          tagged ? 'Mentions' : 'Comments',
          comment.author,
          tagged ? 'mentioned you' : 'commented',
          preview,
          comment.created);
    }
    for (final file in (fields['attachment'] as List? ?? []).whereType<Map>()) {
      final at = DateTime.tryParse('${file['created']}');
      if (at != null) {
        yield InboxEvent(
            "$prefix:f:${file['id']}",
            issue,
            'Attachments',
            actor(file['author']),
            'attached a file',
            file['filename'] ?? '',
            at);
      }
    }
    final taggedDescription = mentions(fields['description']);
    var descriptionAt = DateTime.tryParse(fields['created'] as String? ?? '');
    for (final history
        in (data['changelog']?['histories'] as List? ?? []).whereType<Map>()) {
      final at = DateTime.tryParse('${history['created']}');
      if (at == null) continue;
      for (final item in (history['items'] as List? ?? []).whereType<Map>()) {
        final field = '${item['fieldId'] ?? item['field']}'.toLowerCase();
        if (field == 'description' &&
            (descriptionAt == null || at.isAfter(descriptionAt))) {
          descriptionAt = at;
        }
        final kind = const {
          'status': 'Status',
          'priority': 'Priority',
          'assignee': 'Assignments',
          'duedate': 'Due date',
          'labels': 'Labels'
        }[field];
        if (kind == null) continue;
        final action = field == 'assignee'
            ? (item['to'] == me
                ? 'assigned this to you'
                : 'changed the assignee')
            : 'changed the ${kind.toLowerCase()}';
        yield InboxEvent(
            "$prefix:h:${history['id']}:$field",
            issue,
            kind,
            actor(history['author']),
            action,
            "${item['fromString'] ?? 'None'} → ${item['toString'] ?? 'None'}",
            at);
      }
    }
    if (taggedDescription && descriptionAt != null) {
      yield InboxEvent(
          '$prefix:description:mention:${descriptionAt.millisecondsSinceEpoch}',
          issue,
          'Mentions',
          const JiraUser(accountId: '', displayName: 'The description'),
          'mentions you',
          issue.summary,
          descriptionAt);
    }
  }
}
