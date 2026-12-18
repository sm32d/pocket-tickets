import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/issue.dart';
import '../theme.dart';
import 'open_from.dart';

/// One ticket row in the My Tickets / Search lists.
/// Shows key, summary, status, priority, due date and assignee —
/// deliberately more than a summary-only row.

class IssueCard extends StatelessWidget {
  const IssueCard({
    super.key,
    required this.issue,
    required this.onTap,
    this.borderRadius = const BorderRadius.all(groupRadius),
    this.mine = false,
  });

  final Issue issue;
  final VoidCallback onTap;

  /// Set by lists, so neighbouring cards read as one group.
  final BorderRadius borderRadius;

  /// In My Tickets the assignee is always you, so the card says when the
  /// ticket last changed instead and stays shorter.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final quiet = TextStyle(color: scheme.onSurfaceVariant, fontSize: 12);
    final counts = [
      if (issue.comments.isNotEmpty)
        _Count(
          icon: Icons.comment_outlined,
          value: '${issue.comments.length}',
          label: '${issue.comments.length} comments',
        ),
      if (issue.subtasks.isNotEmpty)
        _Count(
          icon: Icons.checklist_outlined,
          value:
              '${issue.subtasks.where((s) => s.done).length}/${issue.subtasks.length}',
          label: 'Subtasks done',
        ),
    ];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, groupGap),
      shape: RoundedRectangleBorder(borderRadius: borderRadius),
      child: Builder(
        builder: (context) => InkWell(
          onTap: () {
            OpenOrigin.mark(context);
            onTap();
          },
          borderRadius: borderRadius,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      issue.key,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        issue.issueType,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                    ),
                    if (issue.isSample) const _SampleChip(),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  issue.summary,
                  maxLines: mine ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      status: issue.status,
                      category: issue.statusCategory,
                    ),
                    PriorityChip(priority: issue.priority),
                    DueChip(issue: issue),
                    if (mine) ...[
                      Text('Updated ${_age(issue.updated)}', style: quiet),
                      ...counts,
                    ],
                  ],
                ),
                if (!mine) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      AssigneeAvatar(user: issue.assignee, radius: 13),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          issue.assignee.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: quiet.copyWith(fontSize: 13),
                        ),
                      ),
                      for (final count in counts) ...[
                        const SizedBox(width: 12),
                        count,
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _age(DateTime time) {
    final local = time.toLocal();
    final now = DateTime.now();
    final days = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(local.year, local.month, local.day))
        .inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
    if (days < 30) return '$days days ago';
    return DateFormat('d MMM yyyy').format(local);
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color, semanticLabel: label),
        const SizedBox(width: 4),
        Text(value, style: TextStyle(color: color, fontSize: 13)),
      ],
    );
  }
}

class _SampleChip extends StatelessWidget {
  const _SampleChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'SAMPLE',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: Theme.of(context).colorScheme.onTertiaryContainer,
        ),
      ),
    );
  }
}

/// Background and text colour for a status. Jira's category, not the name,
/// decides, since every site names its statuses differently.
(Color, Color) statusColors(
  BuildContext context,
  String status,
  String category,
) {
  final scheme = Theme.of(context).colorScheme;
  if (category == 'done') {
    final done = SignalColors.of(context).done;
    return (done.primaryContainer, done.onPrimaryContainer);
  }
  if (status.toLowerCase() == 'blocked') {
    return (scheme.errorContainer, scheme.onErrorContainer);
  }
  if (category == 'indeterminate') {
    // Fixed blue: a wallpaper's accent can look like an alert.
    final progress = SignalColors.of(context).low;
    return (progress.primaryContainer, progress.onPrimaryContainer);
  }
  return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
}

/// A status name, coloured by [statusColors].
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status, required this.category});

  final String status;
  final String category;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = statusColors(context, status, category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

/// The arrow for a priority, and its colour: red for high, blue for low.
(IconData, Color) priorityMark(BuildContext context, String priority) {
  switch (priority) {
    case 'Highest':
    case 'High':
      return (
        Icons.keyboard_double_arrow_up,
        Theme.of(context).colorScheme.error
      );
    case 'Low':
    case 'Lowest':
      return (
        Icons.keyboard_double_arrow_down,
        SignalColors.of(context).low.primary
      );
    default:
      return (
        Icons.drag_handle,
        Theme.of(context).colorScheme.onSurfaceVariant
      );
  }
}

/// A priority name with an arrow for high or low.
class PriorityChip extends StatelessWidget {
  const PriorityChip({super.key, required this.priority, this.onTap});

  final String priority;

  /// Set where the priority can be changed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = priorityMark(context, priority);
    if (onTap == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 2),
          Text(priority, style: const TextStyle(fontSize: 12)),
        ],
      );
    }
    // Where it can be changed it is a chip, like the status beside it.
    return RawChip(
      tooltip: 'Change priority',
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 4),
          Text(priority),
          Icon(
            Icons.arrow_drop_down,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onPressed: onTap,
    );
  }
}

/// The due date, marked when overdue or due soon. Empty without one.
class DueChip extends StatelessWidget {
  const DueChip({super.key, required this.issue});

  final Issue issue;

  @override
  Widget build(BuildContext context) {
    if (issue.dueDate == null) return const SizedBox.shrink();
    final label = DateFormat('d MMM').format(issue.dueDate!);
    final Color color;
    final String text;
    if (issue.isOverdue) {
      color = Theme.of(context).colorScheme.error;
      text = 'Overdue · $label';
    } else if (issue.isDueSoon) {
      color = SignalColors.of(context).warning.primary;
      text = 'Due $label';
    } else {
      color = Theme.of(context).colorScheme.onSurfaceVariant;
      text = 'Due $label';
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.event_outlined, size: 15, color: color),
        const SizedBox(width: 4),
        // Wraps where large text leaves too little width for one line.
        Flexible(
          child: Text(
            text,
            style: TextStyle(
                fontSize: 12, color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// A circle holding a person's initials.
class AssigneeAvatar extends StatelessWidget {
  const AssigneeAvatar({super.key, required this.user, this.radius = 16});

  final JiraUser user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The name is always beside it, so screen readers skip the initials.
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        // An app account is not a person, so it is not the accent colour.
        backgroundColor: user.isApp
            ? scheme.surfaceContainerHighest
            : scheme.primaryContainer,
        child: Text(
          user.initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: radius * 0.75,
            fontWeight: FontWeight.w700,
            color: user.isApp
                ? scheme.onSurfaceVariant
                : scheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}
