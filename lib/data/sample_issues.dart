import '../models/issue.dart';
import '../models/inbox_event.dart';
import '../models/saved_filter.dart';

/// SAMPLE DATA ONLY — clearly labelled in the UI, never real tickets.
///
/// 8 tickets across 3 fake projects, with relative due dates so the
/// overdue / due-soon states always show up when the app is opened.
/// Replace with live data by turning off mock mode in Settings.

const _me = JiraUser(accountId: 'sample-me', displayName: 'Alex Kim');
const _priya = JiraUser(accountId: 'sample-priya', displayName: 'Priya Nair');
const _ahmad = JiraUser(accountId: 'sample-ahmad', displayName: 'Ahmad Tan');
const _mei = JiraUser(accountId: 'sample-mei', displayName: 'Mei Chen');
const _bot = JiraUser(
  accountId: 'sample-automation',
  displayName: 'Automation for Jira',
  isApp: true,
);

DateTime _days(int offset) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day).add(Duration(days: offset));
}

List<InboxEvent> sampleActivity(List<Issue> issues) {
  final now = DateTime.now();
  final web =
      issues.firstWhere((i) => i.key == 'WEB-123', orElse: () => issues.first);
  final ops = issues.firstWhere((i) => i.key == 'OPS-45', orElse: () => web);
  return [
    InboxEvent(
        's1',
        web,
        'Mentions',
        _priya,
        'mentioned you',
        '@Alex Kim, can you confirm the login fix on a slow connection?',
        now.subtract(const Duration(minutes: 12))),
    InboxEvent('s2', ops, 'Assignments', _ahmad, 'assigned this to you',
        ops.summary, now.subtract(const Duration(hours: 1))),
    InboxEvent('s3', web, 'Status', _mei, 'changed the status',
        'To Do → In Progress', _days(-1).add(const Duration(hours: 15))),
    InboxEvent('s4', ops, 'Due date', _priya, 'changed the due date',
        'Tomorrow → Today', _days(-1).add(const Duration(hours: 9))),
    InboxEvent('s5', web, 'Attachments', _bot, 'attached a file',
        'slow-3g-repro.png', _days(-2)),
    InboxEvent('s6', ops, 'Priority', _me, 'changed the priority',
        'High → Highest', _days(-1)),
    InboxEvent('s7', web, 'Labels', _mei, 'changed the labels',
        'login → login, mobile', _days(-2)),
    for (final i in issues)
      for (final c in i.comments)
        InboxEvent(
            '${i.key}:${c.id}',
            i,
            c.body.contains('@Alex Kim') ? 'Mentions' : 'Comments',
            c.author,
            c.body.contains('@Alex Kim') ? 'mentioned you' : 'commented',
            c.body,
            c.created),
  ];
}

/// A fresh list of made-up tickets for sample mode.
List<Issue> sampleIssues() {
  return [
    Issue(
      id: '10001',
      key: 'WEB-123',
      summary: 'Fix customer login timeout on slow connections',
      description:
          'Customers on slow mobile connections are hitting a 30s timeout '
          'during login and getting bounced back to the start screen.\n\n'
          'Repro: throttle to Slow 3G, log in with a test account, '
          'wait for the OTP step — the session expires before the OTP '
          'arrives.\n\n'
          'Likely fix: raise the session timeout for the login flow only, '
          'and show a "still working" state instead of failing silently. '
          'Check with the security team before changing the timeout value.',
      status: 'In Progress',
      statusCategory: 'indeterminate',
      priority: 'High',
      issueType: 'Bug',
      projectKey: 'WEB',
      assignee: _me,
      reporter: _priya,
      dueDate: _days(-1), // overdue
      created: _days(-6),
      updated: _days(0),
      labels: ['auth', 'login', 'mobile'],
      comments: [
        IssueComment(
          id: 'c1',
          author: _priya,
          body:
              '@Alex Kim Support confirmed this is affecting real customers this week — please prioritise. They are happy with a timeout increase as a first fix.',
          created: _days(-2),
        ),
        IssueComment(
          id: 'c2',
          author: _me,
          body:
              'Reproduced on Slow 3G. Session token expires at 30s, OTP SMS takes ~45s. Raising login-flow timeout to 120s and adding a loading state.',
          created: _days(-1),
        ),
        IssueComment(
          id: 'c3',
          author: _bot,
          body: 'Rule: Branch created\n'
              'Branch: feature/WEB-123-login-timeout\n'
              'Moved from To Do to In Progress.\n'
              'Build 482 passed and was deployed to staging.\n'
              'No action needed.',
          created: _days(0),
        ),
      ],
      subtasks: const [
        Subtask(
            key: 'WEB-124',
            summary: 'Reproduce timeout on Slow 3G',
            done: true),
        Subtask(
            key: 'WEB-125',
            summary: 'Raise login-flow session timeout',
            done: false),
        Subtask(
            key: 'WEB-126',
            summary: 'Add "still working" loading state',
            done: false),
      ],
      links: const [
        IssueLink(
          key: 'OPS-45',
          summary:
              'Booking portal: appointment slots not releasing after cancellation',
          relation: 'relates to',
          status: 'To Do',
          statusCategory: 'new',
        ),
        IssueLink(
          key: 'WEB-118',
          summary: 'Add single sign-on audit logging for support triage',
          relation: 'is blocked by',
          status: 'In Review',
          statusCategory: 'indeterminate',
        ),
      ],
      attachments: const [
        Attachment(
            id: 'a1',
            mimeType: 'text/plain',
            filename: 'login-timeout-log.txt',
            sizeBytes: 48210),
        Attachment(
            id: 'a2',
            mimeType: 'image/png',
            filename: 'slow-3g-repro.png',
            sizeBytes: 312400),
      ],
      isSample: true,
    ),
    Issue(
      id: '10002',
      key: 'OPS-45',
      summary:
          'Booking portal: appointment slots not releasing after cancellation',
      description: 'When a user cancels an appointment booking, the slot stays '
          'marked as taken for up to 24 hours instead of being released '
          'immediately.\n\n'
          'Check the cancellation webhook — it looks like the release job '
          'only runs on the nightly batch, not on cancel.',
      status: 'To Do',
      statusCategory: 'new',
      priority: 'Highest',
      issueType: 'Bug',
      projectKey: 'OPS',
      assignee: _me,
      reporter: _ahmad,
      dueDate: _days(0), // due today
      created: _days(-3),
      updated: _days(-1),
      labels: ['portal', 'booking'],
      comments: [
        IssueComment(
          id: 'c3',
          author: _ahmad,
          body:
              'Operations flagged this — branches are seeing empty slots they cannot rebook. Needs a fix before the next campaign.',
          created: _days(-2),
        ),
      ],
      subtasks: const [
        Subtask(
            key: 'OPS-46', summary: 'Trace cancellation webhook', done: false),
        Subtask(
            key: 'OPS-47',
            summary: 'Release slot on cancel, not nightly batch',
            done: false),
      ],
      links: const [
        IssueLink(
          key: 'WEB-123',
          summary: 'Fix customer login timeout on slow connections',
          relation: 'relates to',
          status: 'In Progress',
          statusCategory: 'indeterminate',
        ),
      ],
      attachments: const [],
      isSample: true,
    ),
    Issue(
      id: '10003',
      key: 'WEB-118',
      summary: 'Add single sign-on audit logging for support triage',
      description: 'Support cannot tell whether a failed sign-on was a user '
          'error, an expired session, or a downstream outage.\n\n'
          'Add structured audit logs for each sign-on attempt: '
          'timestamp, outcome, error code, and correlation ID. No '
          'personal data in the logs.',
      status: 'In Review',
      statusCategory: 'indeterminate',
      priority: 'Medium',
      issueType: 'Story',
      projectKey: 'WEB',
      assignee: _me,
      reporter: _mei,
      dueDate: _days(3),
      created: _days(-9),
      updated: _days(0),
      labels: ['sso', 'logging', 'support'],
      comments: [
        IssueComment(
          id: 'c4',
          author: _mei,
          body:
              'PR is up — please check the log redaction. I double-checked: no ID numbers, no full names, correlation ID only.',
          created: _days(0),
        ),
      ],
      subtasks: const [
        Subtask(
            key: 'WEB-119',
            summary: 'Log login attempts with correlation ID',
            done: true),
        Subtask(
            key: 'WEB-120',
            summary: 'Redact personal data from logs',
            done: true),
        Subtask(
            key: 'WEB-121',
            summary: 'Add runbook note for support',
            done: false),
      ],
      attachments: const [
        Attachment(
            id: 'a3',
            mimeType: 'application/json',
            filename: 'audit-log-sample.json',
            sizeBytes: 1840),
      ],
      isSample: true,
    ),
    Issue(
      id: '10004',
      key: 'SUP-78',
      summary: 'Course enrolment email going to spam for Gmail users',
      description:
          'Enrolment confirmation emails for training courses are landing in '
          'spam for Gmail users. Likely SPF/DKIM or the "noreply" sender '
          'name.\n\n'
          'Check the mail headers from a real enrolment email and compare '
          'against the mail provider checklist.\n\n/issues/?filter=f1',
      status: 'Blocked',
      statusCategory: 'indeterminate',
      priority: 'Medium',
      issueType: 'Task',
      projectKey: 'SUP',
      assignee: _me,
      reporter: _priya,
      dueDate: _days(5),
      created: _days(-4),
      updated: _days(-1),
      labels: ['training', 'email'],
      comments: [
        IssueComment(
          id: 'c5',
          author: _me,
          body:
              'Blocked — waiting on the mail provider team to confirm whether DKIM is actually signing these. Chased twice.',
          created: _days(-1),
        ),
      ],
      subtasks: const [],
      attachments: const [],
      isSample: true,
    ),
    Issue(
      id: '10005',
      key: 'WEB-110',
      summary: 'Migrate vulnerability triage notes from spreadsheet to Jira',
      description:
          'Weekly vulnerability triage is still tracked in a spreadsheet. '
          'Move the open items into Jira with the standard fields '
          '(severity, affected system, owner, due date) so nothing falls '
          'through the cracks.',
      status: 'In Progress',
      statusCategory: 'indeterminate',
      priority: 'Low',
      issueType: 'Task',
      projectKey: 'WEB',
      assignee: _me,
      reporter: _ahmad,
      dueDate: _days(7),
      created: _days(-12),
      updated: _days(-2),
      labels: ['vulnerability', 'triage'],
      comments: const [],
      subtasks: const [
        Subtask(
            key: 'WEB-111',
            summary: 'Import open spreadsheet rows',
            done: true),
        Subtask(
            key: 'WEB-112',
            summary: 'Tag severity + owner on each ticket',
            done: false),
      ],
      attachments: const [],
      isSample: true,
    ),
    Issue(
      id: '10006',
      key: 'OPS-52',
      summary: 'Investigate intermittent 500s on the public API status page',
      description: 'The status page shows intermittent 500s, roughly 1 in 200 '
          'requests, only during peak hours. No error spike in the app '
          'logs at the same times, so it may be the load balancer or the '
          'status check itself timing out.',
      status: 'To Do',
      statusCategory: 'new',
      priority: 'High',
      issueType: 'Bug',
      projectKey: 'OPS',
      assignee: _priya,
      reporter: _me,
      dueDate:
          _days(2), // due soon — but assigned to Priya, so it tests the filter
      created: _days(-1),
      updated: _days(-1),
      labels: ['api', 'status-page'],
      comments: [
        IssueComment(
          id: 'c6',
          author: _me,
          body:
              'Assigning to you, Priya — you know the load balancer config better than I do. Happy to pair on it.',
          created: _days(-1),
        ),
      ],
      subtasks: const [],
      attachments: const [],
      isSample: true,
    ),
    Issue(
      id: '10007',
      key: 'SUP-71',
      summary: 'Update support runbook: password reset for locked accounts',
      description: 'The runbook still describes the old password-reset flow. '
          'Update it for the new flow, including the locked-account case '
          'and what support should tell the user to expect.',
      status: 'Done',
      statusCategory: 'done',
      priority: 'Low',
      issueType: 'Task',
      projectKey: 'SUP',
      assignee: _me,
      reporter: _mei,
      dueDate: _days(-5),
      created: _days(-14),
      updated: _days(-5),
      labels: ['runbook', 'docs'],
      comments: [
        IssueComment(
          id: 'c7',
          author: _mei,
          body: 'Reviewed and approved — thanks, this is much clearer now.',
          created: _days(-5),
        ),
      ],
      subtasks: const [
        Subtask(key: 'SUP-72', summary: 'Rewrite reset steps', done: true),
        Subtask(
            key: 'SUP-73', summary: 'Add locked-account section', done: true),
      ],
      attachments: const [],
      isSample: true,
    ),
    Issue(
      id: '10008',
      key: 'WEB-130',
      summary: 'Spike: offline-first caching for field technician app',
      description:
          'Field technicians lose connectivity on site and the app currently '
          'fails hard. Spike a small offline cache: queue submissions '
          'locally and sync when back online.\n\n'
          'Timebox: 2 days. Outcome is a short note + recommendation, '
          'not production code.',
      status: 'To Do',
      statusCategory: 'new',
      priority: 'Medium',
      issueType: 'Spike',
      projectKey: 'WEB',
      assignee: _me,
      reporter: _me,
      dueDate: _days(10),
      created: _days(0),
      updated: _days(0),
      labels: ['offline-first', 'spike'],
      comments: const [],
      subtasks: const [],
      attachments: const [],
      isSample: true,
    ),
  ];
}

/// The statuses a ticket can be moved to from the detail screen.
/// In live mode these are replaced by the real transitions from
/// GET /rest/api/3/issue/{key}/transitions — see jira_api_service.dart.
const List<String> sampleTransitions = [
  'To Do',
  'In Progress',
  'In Review',
  'Blocked',
  'Done',
];

/// Made-up saved filters. Sample data cannot run JQL, so each one carries
/// its own test of a ticket.
List<({SavedFilter filter, bool Function(Issue) matches})> sampleFilters() {
  ({SavedFilter filter, bool Function(Issue) matches}) entry(
    String id,
    String name,
    String jql,
    bool Function(Issue) matches, {
    JiraUser owner = _me,
    bool starred = true,
  }) =>
      (
        filter: SavedFilter(
          id: id,
          name: name,
          jql: jql,
          owner: owner.displayName,
          starred: starred,
        ),
        matches: matches,
      );

  return [
    entry(
      'f1',
      'My unfinished',
      'assignee = currentUser() AND statusCategory != Done',
      (i) => i.assignee.accountId == _me.accountId && !i.isDone,
    ),
    entry(
      'f2',
      'Overdue across projects',
      'duedate < now() AND statusCategory != Done',
      (i) => i.isOverdue,
    ),
    entry(
      'f3',
      'High priority',
      'priority in (Highest, High) AND statusCategory != Done',
      (i) => (i.priority == 'Highest' || i.priority == 'High') && !i.isDone,
      owner: _priya,
    ),
    entry(
      'f4',
      'Website',
      'project = WEB ORDER BY updated DESC',
      (i) => i.projectKey == 'WEB',
    ),
    entry(
      'f5',
      'Open bugs',
      'issuetype = Bug AND statusCategory != Done',
      (i) => i.issueType == 'Bug' && !i.isDone,
      owner: _ahmad,
    ),
    entry(
      'f6',
      'Waiting for review',
      'status = "In Review"',
      (i) => i.status == 'In Review',
      owner: _mei,
    ),
    entry(
      'f7',
      'Support queue',
      'project = SUP AND statusCategory != Done',
      (i) => i.projectKey == 'SUP' && !i.isDone,
      owner: _ahmad,
      starred: false,
    ),
    entry(
      'f8',
      'Recently done',
      'statusCategory = Done AND updated >= -14d',
      (i) => i.isDone,
      owner: _priya,
      starred: false,
    ),
  ];
}
