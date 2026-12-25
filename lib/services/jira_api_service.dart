import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart'
    show PlatformException, MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../data/sample_issues.dart';
import '../models/issue.dart';
import '../models/inbox_event.dart';
import '../models/mentions.dart';
import '../models/saved_filter.dart';
import 'device_files.dart';
import 'field_prefs.dart';
import 'search_history.dart';

/// Which site and account the app is using, and whether it is sample data.
class JiraConnection {
  final String siteUrl; // e.g. https://your-site.atlassian.net
  final String email;
  final bool isMock;

  const JiraConnection({
    required this.siteUrl,
    required this.email,
    required this.isMock,
  });

  /// HTTPS origin of the site, with no path or trailing slash.
  String get baseUrl {
    return _origin(siteUrl);
  }

  static String _origin(String siteUrl) {
    final url = siteUrl.trim().replaceFirst(
          RegExp(r'^https?://', caseSensitive: false),
          '',
        );
    final uri = Uri.tryParse('https://$url');
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        url.split(RegExp(r'[/?#]')).first.contains('@') ||
        uri.host.contains('%')) {
      throw const JiraApiException(
          'Enter a Jira site URL without login details.');
    }
    return uri.origin;
  }
}

/// A failure with a [message] fit to show the user, and the HTTP
/// [statusCode] where there was one.
class JiraApiException implements Exception {
  final String message;
  final int? statusCode;

  const JiraApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

/// A status a ticket can move to.
/// A ticket as last read, for showing at once when it is opened again.
///
/// It carries the field choices too: reading them from secure storage takes
/// long enough to show a loader, even for a ticket already in hand.
typedef CachedTicket = ({
  Issue issue,
  List<Transition> transitions,
  List<PriorityChoice> priorities,
  Set<String> hidden,
  List<String> order,
  bool showTip,
});

class Transition {
  const Transition(
    this.name, {
    this.id = '',
    this.category = 'indeterminate',
    this.needs = const [],
    this.resolutions = const {},
  });

  factory Transition.fromJson(Map<String, dynamic> json) {
    final to = json['to'] as Map<String, dynamic>?;
    final needs = <String>[];
    final resolutions = <String, String>{};
    final fields = json['fields'] as Map<String, dynamic>? ?? {};
    for (final entry in fields.entries) {
      final field = entry.value;
      if (field is! Map ||
          field['required'] != true ||
          field['hasDefaultValue'] == true) {
        continue;
      }
      if (entry.key == 'resolution') {
        for (final value in field['allowedValues'] as List? ?? []) {
          if (value is Map) {
            resolutions['${value['id']}'] = '${value['name']}';
          }
        }
        if (resolutions.isNotEmpty) continue;
      }
      needs.add('${field['name'] ?? entry.key}');
    }
    return Transition(
      to?['name'] as String? ?? '',
      id: json['id']?.toString() ?? '',
      category:
          (to?['statusCategory'] as Map?)?['key'] as String? ?? 'indeterminate',
      needs: needs,
      resolutions: resolutions,
    );
  }

  final String name;
  final String id;
  final String category; // 'new' | 'indeterminate' | 'done'

  /// Required fields the app cannot fill in.
  final List<String> needs;

  /// Resolutions to choose from by id, where Jira insists on one.
  final Map<String, String> resolutions;

  bool get closes => category == 'done';
}

/// A priority a ticket can be given.
class PriorityChoice {
  const PriorityChoice(this.id, this.name);

  final String id;
  final String name;
}

/// One page of tickets. [more] fetches the next, and is null on the last.
class IssuePage extends UnmodifiableListView<Issue> {
  IssuePage(super.source, {this.more, this.events = const []});
  final List<InboxEvent> events;

  final Future<IssuePage> Function()? more;
}

/// One page of saved filters. [more] fetches the next, and is null on the
/// last.
class FilterPage extends UnmodifiableListView<SavedFilter> {
  FilterPage(super.source, {this.more});

  final Future<FilterPage> Function()? more;
}

/// Jira Cloud ONLY — REST API v3, host `xxx.atlassian.net`.
///
/// Auth is Basic Auth: base64(email + ':' + apiToken). No SSO, no OAuth,
/// no Data Center / Server fallback. The API token is a password: it is
/// stored only in flutter_secure_storage (Keychain on iOS, AES with a
/// Keystore-protected key on Android), never in plain text, never
/// in git, and never logged.
///
/// In mock mode every method returns sample data instead of hitting the
/// network, so the whole app can be tried with no credentials at all.
class JiraApiService {
  JiraApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  // Secure storage keys. Values are never printed or written to files.
  static const _siteUrlKey = 'jira_site_url';
  static const _emailKey = 'jira_email';
  static const _tokenKey = 'jira_api_token';

  static const _storage = FlutterSecureStorage();

  JiraConnection? _connection;
  String? _apiToken; // held in memory only, for the current session

  // In-memory mock state, so status changes / comments / subtask ticks
  // made in mock mode stick around while the app is running.
  List<Issue>? _mockIssues;
  int _sampleFileId = 0;

  /// Sample mode's saved filters, including any made while it runs.
  List<({SavedFilter filter, bool Function(Issue)? matches})>? _mockFilters;

  static const _pinsKey = 'inbox_pins';
  final _livePins = <String>{};
  final _samplePins = <String>{};
  Set<String> get _pins => isMock ? _samplePins : _livePins;
  bool pinned(String key) => _pins.contains(key);

  Future<void> togglePin(String key) async {
    if (!_issueKey.hasMatch(key)) return;
    final next = {..._pins};
    if (!next.remove(key)) {
      if (next.length >= 50) {
        throw const JiraApiException(
            'Unpin a ticket first. You can pin up to 50.');
      }
      next.add(key);
    }
    final target = _pins;
    if (!isMock) {
      await _storage.write(key: _pinsKey, value: next.join(','));
    }
    target
      ..clear()
      ..addAll(next);
  }

  static const _recentKey = 'offline_recent_v1';
  static const _draftKey = 'offline_drafts_v1';
  final _recent = <String, Map<String, dynamic>>{};
  final uncertainPosts = <String>{};
  Future<void> _writes = Future.value();
  bool storageFailed = false;

  // Serialise changes so a slow write cannot resurrect a cleared draft.
  Future<void> _saveLocal(String key, String value) {
    return _writes = _writes.then((_) async {
      try {
        await _storage.write(key: key, value: value);
      } on PlatformException {
        storageFailed = true;
      } on MissingPluginException {
        storageFailed = true;
      }
    });
  }

  final draftOffsets = <String, Map<String, int>>{};
  final draftFormats = <String, String>{};
  final pendingFiles = <String, List<({String name, Uint8List bytes})>>{};
  final postedFiles = <String, List<Attachment>>{};

  Future<void> saveDraft(String key, String text,
      {bool? uncertain, String? formats}) async {
    if (formats != null) draftFormats[key] = formats;
    if (_connection == null) return;
    if (text.isEmpty && uncertain != true) {
      drafts.remove(key);
      draftFormats.remove(key);
      draftMentions[key]?.clear();
      uncertainPosts.remove(key);
    } else {
      drafts[key] = text;
      if (uncertain == true) uncertainPosts.add(key);
      if (uncertain == false) uncertainPosts.remove(key);
    }
    if (!isMock) {
      await _saveLocal(
          _draftKey,
          jsonEncode({
            for (final entry in drafts.entries)
              entry.key: {
                'text': entry.value,
                'formats': draftFormats[entry.key],
                'mentions': draftMentions[entry.key],
                'pending': uncertainPosts.contains(entry.key),
              }
          }));
    }
  }

  void _resetLocal() {
    _tickets.clear();
    _recent.clear();
    inboxPrefs.clear();
    readEvents.clear();
    inboxAccount = '';
    drafts.clear();
    draftFormats.clear();
    draftOffsets.clear();
    pendingFiles.clear();
    postedFiles.clear();
    draftMentions.clear();
    uncertainPosts.clear();
    storageFailed = false;
  }

  Future<void> _forgetLocal() async {
    _resetLocal();
    await _writes;
    await _storage.delete(key: _inboxKey);
    await _storage.delete(key: _draftKey);
    await _storage.delete(key: _recentKey);
  }

  Future<void> _restoreLocal() async {
    _resetLocal();
    await _writes;
    for (final key in [_inboxKey, _draftKey, _recentKey]) {
      try {
        final items = jsonDecode(await _storage.read(key: key) ?? '{}') as Map;
        if (key == _inboxKey) {
          inboxPrefs
              .addAll(Map<String, String>.from(items['prefs'] as Map? ?? {}));
          readEvents.addAll((items['read'] as List? ?? []).whereType<String>());
          continue;
        }
        for (final entry in items.entries) {
          final id = entry.key as String;
          final item = entry.value as Map<String, dynamic>;
          if (key == _draftKey) {
            drafts[id] = item['text'] as String;
            draftFormats[id] = item['formats'] as String? ?? '';
            draftMentions[id] =
                Map<String, String>.from(item['mentions'] as Map? ?? {});
            if (item['pending'] == true) uncertainPosts.add(id);
          } else {
            DateTime.parse(item['saved']);
            Issue.fromJson(item);
            _recent[id] = item;
          }
        }
      } on FormatException {
        storageFailed = true;
      } on TypeError {
        storageFailed = true;
      } on PlatformException {
        storageFailed = true;
      }
    }
  }

  Issue? savedIssue(String key) =>
      _recent.containsKey(key) ? Issue.fromJson(_recent[key]!) : null;
  DateTime? savedAt(String key) =>
      DateTime.tryParse(_recent[key]?['saved'] ?? '');

  Future<void> _patchSaved(String key, Map<String, dynamic> fields) async {
    _tickets.remove(key);
    final item = _recent[key];
    if (item == null) return;
    (item['fields'] as Map).addAll(fields);
    await _storeRecent(key, item);
  }

  Future<void> _rememberIssue(String key, Map<String, dynamic> data) async {
    final fields = data['fields'] as Map? ?? {};
    // Keep reading fields only. Exclude rendered HTML, file bytes and unrelated Jira metadata.
    final item = <String, dynamic>{
      'saved': DateTime.now().toUtc().toIso8601String(),
      'id': data['id'],
      'key': data['key'],
      'fields': {
        for (final name in const [
          'summary',
          'description',
          'status',
          'priority',
          'issuetype',
          'project',
          'assignee',
          'reporter',
          'duedate',
          'created',
          'updated',
          'labels',
          'comment',
          'subtasks',
          'issuelinks'
        ])
          if (fields.containsKey(name)) name: fields[name]
      },
    };
    await _storeRecent(key, item);
  }

  Future<void> _storeRecent(String key, Map<String, dynamic> item) async {
    _recent.remove(key);
    if (utf8.encode(jsonEncode(item)).length <= 512 * 1024) _recent[key] = item;
    while (_recent.length > 20 ||
        utf8.encode(jsonEncode(_recent)).length > 2 * 1024 * 1024) {
      _recent.remove(_recent.keys.first);
    }
    await _saveLocal(_recentKey, jsonEncode(_recent));
  }

  /// Unsent comments by ticket key, kept separately from reading history.
  final Map<String, String> drafts = {};

  /// Who each draft mentions.
  final Map<String, Map<String, String>> draftMentions = {};

  bool get isConnected => _connection != null;
  bool get isMock => _connection?.isMock ?? true;
  JiraConnection? get connection => _connection;
  String get siteUrl => _connection?.siteUrl ?? '';
  String get email => _connection?.email ?? '';

  /// Connect with exactly three inputs: site URL, email, API token.
  /// [useSampleData] skips the network entirely.
  Future<void> connect({
    required String siteUrl,
    required String email,
    required String apiToken,
    required bool useSampleData,
  }) async {
    final trimmedSite = siteUrl.trim();
    final trimmedEmail = email.trim();

    if (useSampleData) {
      _thumbnails.clear();
      _resetLocal();
      _mockIssues = sampleIssues();
      _mockFilters = null;
      _connection = JiraConnection(
        siteUrl: trimmedSite.isEmpty ? 'sample.atlassian.net' : trimmedSite,
        email: trimmedEmail.isEmpty ? 'sample@example.com' : trimmedEmail,
        isMock: true,
      );
      _apiToken = null;
      return;
    }

    if (trimmedSite.isEmpty || trimmedEmail.isEmpty || apiToken.isEmpty) {
      throw const JiraApiException(
        'Enter your Jira site URL, email and API token.',
      );
    }

    final connection = JiraConnection(
      siteUrl: JiraConnection._origin(trimmedSite),
      email: trimmedEmail,
      isMock: false,
    );

    // Verify the credentials before saving them: GET /rest/api/3/myself.
    // A 401 means wrong email/token; a 404 / other error usually means
    // the site URL is wrong.
    final response = await _get(connection, apiToken, '/rest/api/3/myself');
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const JiraApiException(
        'Sign-in failed (401/403). Check your email and API token.',
        401,
      );
    }
    if (response.statusCode != 200) {
      throw JiraApiException(
        'Could not reach Jira (${response.statusCode}). '
        'Check the site URL — it should look like '
        'https://your-site.atlassian.net',
        response.statusCode,
      );
    }

    final oldSite = await _storage.read(key: _siteUrlKey);
    final oldEmail = await _storage.read(key: _emailKey);
    String? origin;
    if (oldSite != null) {
      try {
        origin = JiraConnection._origin(oldSite);
      } on JiraApiException {
        // Invalid legacy settings cannot identify the same account.
      }
    }
    if (origin != connection.baseUrl ||
        oldEmail?.toLowerCase() != trimmedEmail.toLowerCase()) {
      await _forgetAccountData();
    }
    await _restoreLocal();
    _connection = connection;
    _apiToken = apiToken;
    _mockIssues = null;

    // Persist securely. Token is never stored anywhere else.
    await _storage.write(key: _siteUrlKey, value: connection.siteUrl);
    await _storage.write(key: _emailKey, value: trimmedEmail);
    await _storage.write(key: _tokenKey, value: apiToken);
  }

  /// Restore a saved live session on startup. Returns true if one existed.
  /// Mock sessions are not persisted — the app always starts on Connect.
  Future<bool> restoreSavedSession() async {
    final savedSite = await _storage.read(key: _siteUrlKey);
    final savedEmail = await _storage.read(key: _emailKey);
    final savedToken = await _storage.read(key: _tokenKey);
    if (savedSite == null || savedEmail == null || savedToken == null) {
      return false;
    }
    late final String origin;
    try {
      origin = JiraConnection._origin(savedSite);
    } on JiraApiException {
      return false;
    }
    _connection = JiraConnection(
      siteUrl: origin,
      email: savedEmail,
      isMock: false,
    );
    _apiToken = savedToken;
    await _restoreLocal();
    _livePins
      ..clear()
      ..addAll((await _storage.read(key: _pinsKey) ?? '')
          .split(',')
          .where(_issueKey.hasMatch));
    return true;
  }

  /// Sign out: clears the in-memory session and deletes the saved token.
  Future<void> signOut() async {
    _connection = null;
    _apiToken = null;
    _mockIssues = null;
    _mockFilters = null;
    await _forgetAccountData();
    await _storage.delete(key: _siteUrlKey);
    await _storage.delete(key: _emailKey);
    await _storage.delete(key: _tokenKey);
  }

  Future<void> _forgetAccountData() async {
    _projects.clear();
    _thumbnails.clear();
    _livePins.clear();
    _samplePins.clear();
    await _storage.delete(key: _pinsKey);
    await _forgetLocal();
    await SearchHistory.clear();
    await FieldPrefs.forgetCustom();
    await FieldPrefs.resetTip();
    await clearOpenedFiles();
  }

  /// Switch between mock and live without re-entering credentials.
  /// Switching to live requires a saved token; switching to mock is
  /// always allowed.
  Future<void> setMockMode(bool useSampleData) async {
    if (_connection == null) return;
    if (useSampleData) {
      _thumbnails.clear();
      _resetLocal();
      _mockIssues ??= sampleIssues();
      _connection = JiraConnection(
        siteUrl: _connection!.siteUrl,
        email: _connection!.email,
        isMock: true,
      );
      return;
    }
    // Back to live: only works if a token is still stored.
    final savedToken = await _storage.read(key: _tokenKey);
    if (savedToken == null) {
      throw const JiraApiException(
        'No saved API token. Reconnect with your email and token.',
      );
    }
    _apiToken = savedToken;
    await _restoreLocal();
    _mockIssues = null;
    _connection = JiraConnection(
      siteUrl: _connection!.siteUrl,
      email: _connection!.email,
      isMock: false,
    );
  }

  /// Whether a token is saved, so sample mode can switch straight to live.
  Future<bool> hasSavedToken() async =>
      await _storage.read(key: _tokenKey) != null;

  // ------------------------------------------------------------------
  // Issues
  // ------------------------------------------------------------------
  /// Asks Jira who we are. Throws if the saved token no longer works.
  Future<void> checkConnection() async {
    if (_connection == null || isMock) return;
    _check(await _get(_connection!, _apiToken!, '/rest/api/3/myself'));
  }

  /// "My Tickets": issues assigned to the current user, not done.
  /// Works on any site, as it names no project or status.
  Future<IssuePage> fetchMyIssues() async {
    if (_connection == null) return IssuePage(const []);
    if (isMock) return IssuePage(_mockMine());

    final page = await searchIssuesByJql(
      'assignee = currentUser() AND statusCategory != Done '
      'ORDER BY due ASC, updated DESC',
    );
    // Some searches answer a dead token with nothing rather than an error.
    if (page.isEmpty) await checkConnection();
    return page;
  }

  /// The sample version of the same list: the sample user's open tickets.
  List<Issue> _mockMine() => [
        for (final issue in _mockIssues ?? sampleIssues())
          if (issue.assignee.accountId == 'sample-me' && !issue.isDone) issue,
      ];

  static const _inboxKey = 'inbox_preferences_v1';
  final inboxPrefs = <String, String>{};
  final readEvents = <String>{};
  String inboxAccount = '';
  Future<void> saveInbox() async {
    if (isMock) return;
    while (readEvents.length > 2000) {
      readEvents.remove(readEvents.first);
    }
    await _saveLocal(_inboxKey,
        jsonEncode({'prefs': inboxPrefs, 'read': readEvents.toList()}));
  }

  ({DateTime? from, DateTime to}) dueWindow(DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    final choice = inboxPrefs['deadline'] ?? 'Today';
    DateTime day(int offset) => DateTime(now.year, now.month, now.day + offset);
    final end = switch (choice) {
      'Overdue' => day(-1),
      'Tomorrow' => day(1),
      'Next 3 days' => day(3),
      'Next 7 days' => day(7),
      'This week' => day(7 - now.weekday),
      'This month' => DateTime(now.year, now.month + 1, 0),
      _ => DateTime.tryParse(choice) ?? start,
    };
    return (
      from:
          choice == 'Overdue' || inboxPrefs['overdue'] == 'yes' ? null : start,
      to: end
    );
  }

  bool mine(String id) =>
      id.isNotEmpty && id == (isMock ? 'sample-me' : inboxAccount);
  bool related(Issue issue) =>
      mine(issue.assignee.accountId) || mine(issue.reporter.accountId);

  Future<void> resolveAccount() async {
    if (isMock || inboxAccount.isNotEmpty) return;
    final session = _connection!;
    try {
      final response = await _get(session, _apiToken!, '/rest/api/3/myself');
      _check(response);
      if (session == _connection) {
        inboxAccount = _decode(response)['accountId'] as String? ?? '';
      }
    } on JiraApiException {
      // Leave editing controls hidden when the account cannot be verified.
    }
  }

  Future<IssuePage> inbox(String view) async {
    final connection = _connection;
    if (connection == null) return IssuePage([]);
    if (view == 'Recent') {
      if (!isMock) {
        return IssuePage(
            _recent.values.toList().reversed.map(Issue.fromJson).toList());
      }
      return IssuePage(
          _tickets.values.toList().reversed.map((t) => t.issue).toList());
    }
    if (view == 'Pinned' && _pins.isEmpty) return IssuePage([]);
    final window = dueWindow(DateTime.now());
    final activity = view == 'Notifications' || view == 'Updated';
    if (isMock) {
      inboxAccount = 'sample-me';
      final all = _mockIssues ?? sampleIssues();
      final matches = all
          .where((i) => switch (view) {
                'Pinned' => pinned(i.key),
                'Reported by me' => i.reporter.accountId == 'sample-me',
                'Notifications' => related(i) ||
                    i.comments.any((c) => c.body.contains('@Alex Kim')),
                'Due by' => i.assignee.accountId == 'sample-me' &&
                    !i.isDone &&
                    i.dueDate != null &&
                    !i.dueDate!.isAfter(window.to) &&
                    (window.from == null || !i.dueDate!.isBefore(window.from!)),
                'Mentions' =>
                  i.comments.any((c) => c.body.contains('@Alex Kim')),
                _ => i.assignee.accountId == 'sample-me',
              })
          .toList()
        ..sort((a, b) => b.updated.compareTo(a.updated));
      return IssuePage(matches,
          events: activity
              ? sampleActivity(matches)
                  .where((e) =>
                      view != 'Notifications' ||
                      related(e.issue) ||
                      e.kind == 'Mentions')
                  .toList()
              : const []);
    }
    if (view == 'Mentions' ||
        view == 'Notifications' ||
        (view == 'Updated' && inboxAccount.isEmpty)) {
      final response = await _get(connection, _apiToken!, '/rest/api/3/myself');
      _check(response);
      final id = _decode(response)['accountId'] as String?;
      if (id == null || id.isEmpty || connection != _connection) {
        throw const JiraApiException('Could not check mentions.');
      }
      inboxAccount = id;
      if (view == 'Notifications') {
        return searchIssuesByJql('updated >= -7d ORDER BY updated DESC',
            activity: true, personal: true);
      }
      if (view == 'Mentions') {
        return searchIssuesByJql('updated >= -7d ORDER BY updated DESC',
            mention: id);
      }
    }
    final days = int.tryParse(inboxPrefs['$view:days'] ?? '');
    final open =
        (inboxPrefs['$view:closed'] ?? (view == 'Updated' ? 'yes' : 'no')) ==
            'no';
    final filters =
        "${open ? ' AND statusCategory != Done' : ''}${days == null || days <= 0 ? '' : ' AND updated >= -${days}d'}";
    final format = DateFormat('yyyy-MM-dd');
    final lower = window.from == null
        ? ''
        : ' AND duedate >= "${format.format(window.from!)}"';
    return searchIssuesByJql(
        switch (view) {
          'Pinned' => 'key in (${_pins.join(',')}) ORDER BY updated DESC',
          'Reported by me' =>
            'reporter = currentUser()$filters ORDER BY updated DESC',
          'Due by' =>
            'assignee = currentUser() AND statusCategory != Done$lower AND duedate <= "${format.format(window.to)}" ORDER BY duedate ASC',
          _ => 'assignee = currentUser()$filters ORDER BY updated DESC',
        },
        activity: activity);
  }

  /// What the Search tab runs unless JQL mode is on. In live mode a ticket
  /// key (or a bare ticket number) is looked up directly, because Jira's
  /// text search never matches keys.
  Future<IssuePage> searchIssues(String query) async {
    final q = query.trim();
    if (_connection == null) return IssuePage(const []);
    if (isMock) {
      final all = _mockIssues ?? sampleIssues();
      if (q.isEmpty) return IssuePage(all);
      final lower = q.toLowerCase();
      return IssuePage(all.where((issue) {
        return issue.key.toLowerCase().contains(lower) ||
            issue.summary.toLowerCase().contains(lower) ||
            issue.description.toLowerCase().contains(lower) ||
            issue.labels.any((l) => l.toLowerCase().contains(lower));
      }).toList());
    }

    if (q.isEmpty) {
      return searchIssuesByJql(
        'assignee = currentUser() ORDER BY updated DESC',
      );
    }
    final keys = [
      if (_issueKey.hasMatch(q)) q.toUpperCase(),
      // "611" means PROJ-611 in one of the projects seen so far.
      if (_ticketNumber.hasMatch(q))
        for (final project in _projects) '$project-$q',
    ];
    final jql = textSearchJql(q);
    JiraApiException? textFailure;
    final results = await Future.wait([
      for (final key in keys) _findByKey(key),
      if (jql != null)
        searchIssuesByJql(jql).onError<JiraApiException>((e, _) {
          final status = e.statusCode;
          if (status != null &&
              status < 500 &&
              status != 408 &&
              status != 429) {
            throw e;
          }
          textFailure = e;
          return IssuePage([]);
        }),
    ]);
    if (textFailure != null && results.every((page) => page.isEmpty)) {
      throw textFailure!;
    }
    final seen = <String>{};
    return IssuePage(
      [
        for (final issues in results)
          for (final issue in issues)
            if (seen.add(issue.key)) issue,
      ],
      // Only the text search, which is last, can run past one page.
      more: jql == null ? null : results.last.more,
    );
  }

  String? linkedKey(String text) {
    final site = _connection;
    if (site == null) return null;
    final urls =
        RegExp(r'https://[^\s<>]+', caseSensitive: false).allMatches(text);
    if (urls.length != 1) return null;
    final uri = Uri.tryParse(
        urls.single.group(0)!.replaceFirst(RegExp(r'[.,;:!?\)\]\}]+$'), ''));
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.origin != Uri.parse(site.baseUrl).origin) {
      return null;
    }
    try {
      final path = uri.pathSegments;
      final key = path.length >= 2 && path.first == 'browse'
          ? path[1]
          : path.length >= 5 &&
                  path[0] == 'jira' &&
                  path[1] == 'software' &&
                  path[path.length - 2] == 'issues'
              ? path.last
              : uri.queryParameters['selectedIssue'];
      if (key != null && _issueKey.hasMatch(key)) return key.toUpperCase();
    } on FormatException {
      return null;
    }
    return null;
  }

  static final _issueKey = RegExp(r'^[A-Za-z][A-Za-z0-9_]*-\d+$');
  static final _ticketNumber = RegExp(r'^\d{1,6}$');

  /// Project keys of tickets fetched this session.
  final Set<String> _projects = {};

  /// JQL for typed words and labels, or null if there is nothing to search.
  /// Jira matches whole words only, so a second clause adds a wildcard to
  /// find words that are only partly typed.
  static String? textSearchJql(String query) {
    final words = query
        .split(RegExp(r'[\s+\-&|!(){}\[\]^~*?\\:/".,;]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return null;
    final clauses = [
      'text ~ "${words.join(' ')}"',
      'text ~ "${words.map((word) => '$word*').join(' ')}"',
      if (!query.contains(RegExp(r'[\s"\\]'))) 'labels = "$query"',
    ];
    return '${clauses.join(' OR ')} ORDER BY updated DESC';
  }

  /// The ticket with this key, or nothing. Jira answers 400 for a key that
  /// does not exist, which is not an error here.
  Future<IssuePage> _findByKey(String key) async {
    try {
      return await searchIssuesByJql('key = "$key"');
    } on JiraApiException catch (e) {
      if (e.statusCode == 400 || e.statusCode == 404) {
        return IssuePage(const []);
      }
      rethrow;
    }
  }

  List<Issue> _issuesFrom(Map<String, dynamic> data) {
    final issues = (data['issues'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(Issue.fromJson)
        .toList();
    _projects.addAll(
      issues.map((i) => i.projectKey).where((key) => key.isNotEmpty),
    );
    return issues;
  }

  Future<IssuePage> searchIssuesByJql(String jql,
      {String? pageToken,
      String? mention,
      bool activity = false,
      bool personal = false}) async {
    if (_connection == null || isMock) {
      return searchIssues(jql);
    }
    final session = _connection;
    final expand = activity ? '&expand=changelog' : '';
    final encoded = Uri.encodeQueryComponent(jql);
    final after = pageToken == null
        ? ''
        : '&nextPageToken=${Uri.encodeQueryComponent(pageToken)}';
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/search/jql?jql=$encoded&maxResults=50$after$expand&fields='
      'summary,description,status,priority,issuetype,project,'
      'assignee,reporter,duedate,created,updated,labels,comment,'
      'subtasks,attachment',
    );
    _check(response);
    final data = _decode(response);
    if (session != _connection) {
      throw const JiraApiException('Session changed.');
    }
    final next = data['nextPageToken'] as String?;
    if (mention != null) {
      bool matches(dynamic node) {
        if (node is List) return node.any(matches);
        if (node is! Map) return false;
        if (node['type'] == 'mention') return node['attrs']?['id'] == mention;
        return matches(node['content']);
      }

      data['issues'] = [
        for (final item in data['issues'] as List? ?? [])
          if (matches(item['fields']?['description']) ||
              (item['fields']?['comment']?['comments'] as List? ?? [])
                  .any((c) => matches(c['body'])))
            item
      ];
    }
    final issues = _issuesFrom(data);
    final raw = (data['issues'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    return IssuePage(
      issues,
      events: [
        if (activity)
          for (var i = 0; i < issues.length; i++)
            for (final event
                in InboxEvent.fromTicket(issues[i], raw[i], inboxAccount))
              if (!personal || event.kind == 'Mentions' || related(issues[i]))
                event
      ],
      more: next == null
          ? null
          : () => searchIssuesByJql(jql,
              pageToken: next,
              mention: mention,
              activity: activity,
              personal: personal),
    );
  }

  // ------------------------------------------------------------------
  // Saved filters
  // ------------------------------------------------------------------
  List<({SavedFilter filter, bool Function(Issue)? matches})> get _samples =>
      _mockFilters ??= [...sampleFilters()];

  String? embeddedQuery(String value) {
    if (_connection == null) return null;
    if (isMock && value == '/issues/?filter=f1') return 'filter = f1';
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.origin != Uri.parse(_connection!.baseUrl).origin ||
        !RegExp(r'^/issues/?$').hasMatch(uri.path)) {
      return null;
    }
    try {
      final query = uri.queryParameters['jql']?.trim();
      if (query != null && query.isNotEmpty) return query;
      final id = uri.queryParameters['filter'] ?? '';
      if (RegExp(r'^[0-9]+$').hasMatch(id)) return 'filter = $id';
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<IssuePage> embeddedResults(String query) async {
    if (!isMock) return searchIssuesByJql(query);
    for (final entry in _samples) {
      if (query == 'filter = ${entry.filter.id}' || query == entry.filter.jql) {
        return runFilter(entry.filter);
      }
    }
    throw JiraApiException('Unknown sample filter.');
  }

  /// The filters you have starred, by name.
  Future<List<SavedFilter>> fetchStarredFilters() async {
    if (_connection == null) return const [];
    final List<SavedFilter> filters;
    if (isMock) {
      filters = [
        for (final sample in _samples)
          if (sample.filter.starred) sample.filter,
      ];
    } else {
      final response = await _get(
        _connection!,
        _apiToken!,
        '/rest/api/3/filter/favourite',
      );
      _check(response);
      filters = [
        for (final json in _decodeList(response))
          if (json is Map<String, dynamic>) SavedFilter.fromJson(json),
      ];
    }
    return filters
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Every filter you are allowed to see whose name contains [name].
  Future<FilterPage> searchFilters(String name, {int startAt = 0}) async {
    if (_connection == null) return FilterPage(const []);
    final typed = name.trim();
    if (isMock) {
      final lower = typed.toLowerCase();
      return FilterPage([
        for (final sample in _samples)
          if (sample.filter.name.toLowerCase().contains(lower)) sample.filter,
      ]);
    }
    final match = typed.isEmpty
        ? ''
        : '&filterName=${Uri.encodeQueryComponent(typed)}'
            '&isSubstringMatch=true';
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/filter/search?orderBy=name&maxResults=50'
      '&startAt=$startAt&expand=jql,owner,favourite$match',
    );
    _check(response);
    final data = _decode(response);
    final values = (data['values'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final next = startAt + values.length;
    return FilterPage(
      values.map(SavedFilter.fromJson),
      more: data['isLast'] != false || values.isEmpty
          ? null
          : () => searchFilters(name, startAt: next),
    );
  }

  /// Saves [jql] as a new filter in Jira and stars it. In sample mode [jql]
  /// is what was typed, and lasts until the app closes.
  Future<SavedFilter> saveFilter(String name, String jql) async {
    if (_connection == null) {
      throw const JiraApiException('Not connected.');
    }
    if (isMock) {
      final taken = _samples.any(
        (s) => s.filter.name.toLowerCase() == name.toLowerCase(),
      );
      if (taken) {
        throw const JiraApiException('A filter with this name already exists.');
      }
      final filter = SavedFilter(
        id: 'saved-${_samples.length + 1}',
        name: name,
        jql: jql,
        starred: true,
      );
      _samples.add((filter: filter, matches: null));
      return filter;
    }
    final response = await _post(
      _connection!,
      _apiToken!,
      '/rest/api/3/filter',
      {'name': name, 'jql': jql},
      onTimeout: 'Jira did not answer in time. The filter may have been '
          'saved. Check All filters.',
    );
    _check(response);
    final saved = SavedFilter.fromJson(_decode(response));
    // Jira saves filters unstarred. If only the star fails, the filter
    // still exists, so report it as saved and let the star be tapped.
    try {
      return await setFilterStarred(saved, true);
    } on JiraApiException {
      return saved;
    }
  }

  /// Stars or unstars a filter.
  Future<SavedFilter> setFilterStarred(SavedFilter filter, bool starred) async {
    if (_connection == null) {
      throw const JiraApiException('Not connected.');
    }
    final changed = filter.copyWith(starred: starred);
    if (isMock) {
      final index = _samples.indexWhere((s) => s.filter.id == filter.id);
      if (index >= 0) {
        _samples[index] = (filter: changed, matches: _samples[index].matches);
      }
      return changed;
    }
    final path =
        '/rest/api/3/filter/${Uri.encodeComponent(filter.id)}/favourite';
    _check(
      starred
          ? await _put(_connection!, _apiToken!, path, const {})
          : await _delete(_connection!, _apiToken!, path),
    );
    return changed;
  }

  /// The tickets a saved filter finds.
  Future<IssuePage> runFilter(SavedFilter filter) async {
    if (!isMock) return searchIssuesByJql(filter.jql);
    for (final sample in _samples) {
      final matches = sample.matches;
      if (sample.filter.id == filter.id && matches != null) {
        return IssuePage(
          (_mockIssues ?? sampleIssues()).where(matches).toList(),
        );
      }
    }
    return searchIssues(filter.jql);
  }

  /// Full detail for one issue, including comments / subtasks /
  /// attachments. In mock mode this just returns the in-memory copy.
  Future<Issue> fetchIssue(String key) async {
    final session = _connection;
    if (_connection == null) {
      throw const JiraApiException('Not connected.');
    }
    if (isMock) {
      final all = _mockIssues ?? sampleIssues();
      return all.firstWhere(
        (issue) => issue.key == key,
        orElse: () => all.first,
      );
    }
    final response = await _get(
      _connection!,
      _apiToken!,
      // All fields, with names and types, so each site's own custom
      // fields can be shown.
      '/rest/api/3/issue/${Uri.encodeComponent(key)}?fields=*all&expand=names,schema,renderedFields',
    );
    if (session != _connection) {
      throw const JiraApiException('Session changed.');
    }
    if ([403, 404].contains(response.statusCode)) {
      _tickets.remove(key);
      _recent.remove(key);
      await _saveLocal(_recentKey, jsonEncode(_recent));
    }
    _check(response);
    final data = _decode(response);
    var issue = Issue.fromJson(data);
    if (issue.incompleteComments) {
      // Jira may embed the tail of the thread. Start at zero in a known order.
      final comments = <String, Map<String, dynamic>>{};
      var offset = 0;
      var total = issue.commentCount;
      try {
        do {
          if (session != _connection) {
            throw const JiraApiException('Session changed.');
          }
          final page = await _get(session!, _apiToken!,
              '/rest/api/3/issue/${Uri.encodeComponent(key)}/comment?orderBy=created&startAt=$offset&maxResults=100&expand=renderedBody');
          _check(page);
          final body = _decode(page);
          final rows = body['comments'] as List? ?? [];
          if ((body['startAt'] ?? offset) != offset || rows.isEmpty) break;
          total = body['total'] as int? ?? total;
          for (final row in rows.whereType<Map<String, dynamic>>()) {
            if (row['id'] != null) comments[row['id'].toString()] = row;
          }
          offset += rows.length;
          if (comments.length < offset) break;
        } while (offset < total);
        if (comments.length == total && total > 0) {
          data['fields']['comment'] = {
            'startAt': 0,
            'total': total,
            'comments': comments.values.toList()
          };
          issue = Issue.fromJson(data);
        }
      } on JiraApiException catch (e) {
        if (e.statusCode == 401) rethrow;
        // The embedded comments remain readable with an incomplete-thread warning.
      }
    }
    if (session != _connection) {
      throw const JiraApiException('Session changed.');
    }
    await _rememberIssue(issue.key, data);
    return issue;
  }

  /// The statuses this issue can move to, from
  /// GET /rest/api/3/issue/{key}/transitions.
  Future<List<Transition>> fetchTransitions(String key) async {
    if (_connection == null) return [];
    if (isMock) {
      return [
        for (final name in sampleTransitions)
          Transition(
            name,
            category: name == 'Done' ? 'done' : 'indeterminate',
          ),
      ];
    }
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(key)}/transitions?expand=transitions.fields',
    );
    _check(response);
    final data = _decode(response);
    return (data['transitions'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(Transition.fromJson)
        .where((t) => t.name.isNotEmpty)
        .toList();
  }

  /// Submit the selected transition ID. Sample tickets use the destination name.
  Future<Issue> transitionIssue(
    Issue issue,
    String newStatus, {
    required String transitionId,
    String? resolutionId,
  }) async {
    if (_connection == null) return issue;
    if (isMock) {
      final updated = issue.copyWith(
        status: newStatus,
        statusCategory: newStatus == 'Done' ? 'done' : 'indeterminate',
      );
      _replaceMockIssue(updated);
      return updated;
    }

    final post = await _post(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}/transitions',
      {
        'transition': {'id': transitionId},
        if (resolutionId != null)
          'fields': {
            'resolution': {'id': resolutionId},
          },
      },
    );
    _check(post);
    try {
      return await fetchIssue(issue.key);
    } on JiraApiException {
      return issue.copyWith(status: newStatus);
    }
  }

  /// People to offer after an '@' in a comment. Before anything is typed,
  /// those already on the ticket; then whoever Jira finds who can see it.
  Future<List<JiraUser>> searchPeople(Issue issue, String query) async {
    if (_connection == null) return [];
    final typed = query.trim().toLowerCase();
    if (typed.isEmpty || isMock) {
      final from = typed.isEmpty ? [issue] : (_mockIssues ?? const <Issue>[]);
      final people = <String, JiraUser>{
        for (final ticket in from)
          for (final user in [
            ticket.assignee,
            ticket.reporter,
            for (final comment in ticket.comments) comment.author,
          ])
            if (user.accountId.isNotEmpty && !user.isApp) user.accountId: user,
      };
      return people.values
          .where((user) => user.displayName.toLowerCase().contains(typed))
          .take(8)
          .toList();
    }
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/user/viewissue/search?issueKey=${Uri.encodeQueryComponent(issue.key)}'
      '&query=${Uri.encodeQueryComponent(query.trim())}&maxResults=20',
    );
    _check(response);
    Object? data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      // Reported below.
    }
    if (data is! List) {
      throw const JiraApiException('Could not look up people.');
    }
    return [
      for (final user in data.whereType<Map<String, dynamic>>())
        // Leaves out apps, customers and closed accounts.
        if ((user['accountType'] ?? 'atlassian') == 'atlassian' &&
            user['active'] != false)
          JiraUser.fromJson(user),
    ].take(8).toList();
  }

  /// Set the due date, or clear it with null, with
  /// PUT /rest/api/3/issue/{key}. Jira takes a plain date, `yyyy-MM-dd`.
  Future<Issue> setDueDate(Issue issue, DateTime? date) async {
    if (_connection == null) return issue;
    final day = date == null ? null : DateTime(date.year, date.month, date.day);
    final updated = issue.copyWith(dueDate: day, clearDueDate: day == null);
    if (isMock) {
      _replaceMockIssue(updated);
      return updated;
    }
    final session = _connection;
    final response = await _put(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}',
      {
        'fields': {
          'duedate': day == null ? null : DateFormat('yyyy-MM-dd').format(day),
        },
      },
    );
    _check(response);
    if (session == _connection) {
      await _patchSaved(issue.key, {
        'duedate': day == null ? null : DateFormat('yyyy-MM-dd').format(day)
      });
    }
    return updated;
  }

  /// Existing labels starting with [typed], for suggestions. Jira offers
  /// them across the whole site, from
  /// GET /rest/api/3/jql/autocompletedata/suggestions. Failures give none,
  /// since a label can always be typed in full.
  Future<List<String>> searchLabels(String typed) async {
    final query = typed.trim();
    if (_connection == null || query.isEmpty) return [];
    if (isMock) {
      final lower = query.toLowerCase();
      return {
        for (final ticket in _mockIssues ?? const <Issue>[])
          for (final label in ticket.labels)
            if (label.toLowerCase().startsWith(lower)) label,
      }.take(8).toList();
    }
    try {
      final response = await _get(
        _connection!,
        _apiToken!,
        '/rest/api/3/jql/autocompletedata/suggestions?fieldName=labels'
        '&fieldValue=${Uri.encodeQueryComponent(query)}',
      );
      _check(response);
      final results = _decode(response)['results'];
      if (results is! List) return [];
      return [
        for (final item in results.whereType<Map<String, dynamic>>())
          if (item['value'] is String) item['value'] as String,
      ].take(8).toList();
    } on JiraApiException {
      return [];
    }
  }

  /// Add or remove one label, with PUT /rest/api/3/issue/{key} and an
  /// `update` operation, so labels others changed meanwhile are kept.
  Future<Issue> changeLabel(
    Issue issue,
    String label, {
    required bool add,
  }) async {
    if (_connection == null) return issue;
    final labels = [
      for (final existing in issue.labels)
        if (existing != label) existing,
      if (add) label,
    ];
    final updated = issue.copyWith(labels: labels);
    if (isMock) {
      _replaceMockIssue(updated);
      return updated;
    }
    final session = _connection;
    final response = await _put(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}',
      {
        'update': {
          'labels': [
            {add ? 'add' : 'remove': label},
          ],
        },
      },
    );
    _check(response);
    if (session == _connection) {
      await _patchSaved(issue.key, {'labels': labels});
    }
    return updated;
  }

  /// The priorities this ticket allows, from
  /// GET /rest/api/3/issue/{key}/editmeta. Empty where the priority is not
  /// on the ticket's edit screen, so it cannot be changed from here.
  Future<List<PriorityChoice>> fetchPriorities(String key) async {
    if (_connection == null) return [];
    if (isMock) {
      return [
        for (final name in const ['Highest', 'High', 'Medium', 'Low', 'Lowest'])
          PriorityChoice(name, name),
      ];
    }
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(key)}/editmeta',
    );
    _check(response);
    final fields = _decode(response)['fields'];
    final priority = fields is Map ? fields['priority'] : null;
    final allowed = priority is Map ? priority['allowedValues'] : null;
    return [
      if (allowed is List)
        for (final value in allowed.whereType<Map<String, dynamic>>())
          if (value['id'] != null && value['name'] != null)
            PriorityChoice('${value['id']}', '${value['name']}'),
    ];
  }

  /// Give the ticket [choice] as its priority, with
  /// PUT /rest/api/3/issue/{key}.
  Future<Issue> setPriority(Issue issue, PriorityChoice choice) async {
    if (_connection == null) return issue;
    final updated = issue.copyWith(priority: choice.name);
    if (isMock) {
      _replaceMockIssue(updated);
      return updated;
    }
    final session = _connection;
    final response = await _put(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}',
      {
        'fields': {
          'priority': {'id': choice.id},
        },
      },
    );
    _check(response);
    if (session == _connection) {
      await _patchSaved(issue.key, {
        'priority': {'id': choice.id, 'name': choice.name}
      });
    }
    return updated;
  }

  /// People this ticket can be assigned to, from
  /// GET /rest/api/3/user/assignable/search. Sample mode offers everyone
  /// who appears on the sample tickets.
  Future<List<JiraUser>> searchAssignable(Issue issue, String query) async {
    if (_connection == null) return [];
    final typed = query.trim();
    if (isMock) {
      final people = <String, JiraUser>{
        for (final ticket in _mockIssues ?? [issue])
          for (final user in [
            ticket.assignee,
            ticket.reporter,
            for (final comment in ticket.comments) comment.author,
          ])
            if (user.accountId.isNotEmpty && !user.isApp) user.accountId: user,
      };
      return people.values
          .where(
            (user) =>
                user.displayName.toLowerCase().contains(typed.toLowerCase()),
          )
          .toList();
    }
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/user/assignable/search?issueKey=${Uri.encodeQueryComponent(issue.key)}'
      '&query=${Uri.encodeQueryComponent(typed)}&maxResults=30',
    );
    _check(response);
    Object? data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      // Reported below.
    }
    if (data is! List) {
      throw const JiraApiException('Could not look up people.');
    }
    return [
      for (final user in data.whereType<Map<String, dynamic>>())
        // Leaves out apps and closed accounts.
        if ((user['accountType'] ?? 'atlassian') == 'atlassian' &&
            user['active'] != false)
          JiraUser.fromJson(user),
    ];
  }

  /// Give the ticket to [person], or to no one when null, with
  /// PUT /rest/api/3/issue/{key}/assignee.
  Future<Issue> assignIssue(Issue issue, JiraUser? person) async {
    if (_connection == null) return issue;
    final updated = issue.copyWith(assignee: person ?? JiraUser.unassigned);
    if (isMock) {
      _replaceMockIssue(updated);
      return updated;
    }
    final session = _connection;
    final response = await _put(
      _connection!,
      _apiToken!,
      '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}/assignee',
      {'accountId': person?.accountId},
    );
    _check(response);
    if (session == _connection) {
      await _patchSaved(issue.key, {
        'assignee': person == null
            ? null
            : {'accountId': person.accountId, 'displayName': person.displayName}
      });
    }
    return updated;
  }

  /// Jira's attachment ID is not the ADF media UUID. Read only the redirect
  /// path, without following it or retaining the signed URL.
  Future<String?> _mediaId(Attachment file) async {
    if (isMock) return file.id;
    final request = http.Request(
        'GET',
        Uri.parse(
            '${_connection!.baseUrl}/rest/api/3/attachment/content/${Uri.encodeComponent(file.id)}?redirect=true'))
      ..followRedirects = false
      ..headers.addAll(
          _headers(_connection!.email, _apiToken!)..remove('Content-Type'));
    try {
      final response =
          await _client.send(request).timeout(const Duration(seconds: 12));
      await response.stream.listen(null).cancel();
      if (![301, 302, 303, 307, 308].contains(response.statusCode)) return null;
      final uri = Uri.tryParse(response.headers['location'] ?? '');
      if (uri == null ||
          uri.scheme != 'https' ||
          !uri.host.endsWith('.atlassian.com')) {
        return null;
      }
      return RegExp(
              r'/file/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(?:/|$)',
              caseSensitive: false)
          .firstMatch(uri.path)
          ?.group(1);
    } on TimeoutException {
      return null;
    } on IOException {
      return null;
    } on http.ClientException {
      return null;
    }
  }

  /// Add a comment. Live mode posts ADF to
  /// POST /rest/api/3/issue/{key}/comment. [mentions] maps each '@Name' in
  /// [text] that should notify someone to their account id.
  Future<Issue> addComment(
    Issue issue,
    String text, {
    Map<String, String> mentions = const {},
    String formats = '',
    List<Attachment> files = const [],
    Map<String, int> fileOffsets = const {},
  }) async {
    if (text.trim().isEmpty && files.isEmpty) return issue;
    if (_connection == null) return issue;

    final connection = _connection!;
    final ids = <String, String>{};
    for (final file in files) {
      final id = await _mediaId(file);
      if (connection != _connection) {
        throw const JiraApiException('Session changed.');
      }
      if (id != null) ids[file.id] = id;
    }
    Map<String, dynamic> media(Attachment file) => ids.containsKey(file.id)
        ? {
            'type': file.inlineImage ? 'mediaSingle' : 'mediaGroup',
            if (file.inlineImage) 'attrs': {'layout': 'center'},
            'content': [
              {
                'type': 'media',
                'attrs': {
                  'type': 'file',
                  'collection': '',
                  'id': ids[file.id],
                  if (file.inlineImage) ...{
                    'width': file.width,
                    'height': file.height
                  },
                  'alt': file.filename
                }
              }
            ]
          }
        : {
            'type': 'paragraph',
            'content': [
              {
                'type': 'text',
                'text': file.filename,
                'marks': [
                  {
                    'type': 'link',
                    'attrs': {
                      'href':
                          '${connection.baseUrl}/rest/api/3/attachment/content/${Uri.encodeComponent(file.id)}'
                    }
                  }
                ]
              }
            ]
          };
    Map<String, dynamic> document() {
      final blocks = <Map<String, dynamic>>[];
      var start = 0;
      void append(int end) {
        blocks.addAll(commentBlocks(
            text.substring(start, end),
            formats.length == text.length ? formats.substring(start, end) : '',
            mentions));
        start = end;
      }

      int position(Attachment file) {
        var at = (fileOffsets['uploaded:${file.id}'] ?? text.length)
            .clamp(0, text.length);
        var offset = 0;
        for (final part in splitMentions(text, mentions)) {
          final end = offset + part.text.length;
          if (part.accountId != null && at > offset && at < end) at = offset;
          offset = end;
        }
        final line = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1;
        if (text.startsWith('• ', line) && at <= line + 2) return line;
        return at;
      }

      final positions = files.map(position).toList();
      final order = List<int>.generate(files.length, (i) => i)
        ..sort((a, b) {
          final x = positions[a];
          final y = positions[b];
          return x == y ? a.compareTo(b) : x.compareTo(y);
        });
      for (final i in order) {
        final file = files[i];
        append(positions[i]);
        blocks.add(media(file));
      }
      append(text.length);
      return {'type': 'doc', 'version': 1, 'content': blocks};
    }

    String getShown() => extractText(document());
    if (isMock) {
      final comment = IssueComment(
        // The count keeps two made within a millisecond apart.
        id: 'mock-${issue.comments.length}-'
            '${DateTime.now().millisecondsSinceEpoch}',
        author: const JiraUser(accountId: 'sample-me', displayName: 'Alex Kim'),
        body: getShown(), document: document(),
        created: DateTime.now(),
      );
      final updated = issue.copyWith(
        comments: [...issue.comments, comment],
      );
      _replaceMockIssue(updated);
      return updated;
    }

    Future<http.Response> post() => _post(
        connection,
        _apiToken!,
        '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}/comment',
        {'body': document()});
    var response = await post();
    if (ids.isNotEmpty &&
        [400, 422].contains(response.statusCode) &&
        connection == _connection) {
      ids.clear();
      response = await post();
    }
    if (connection != _connection) {
      throw const JiraApiException('Session changed.');
    }
    _check(response);
    try {
      return await fetchIssue(issue.key);
    } on JiraApiException {
      // Posted, but not re-read: show it, so it is not sent twice.
      return issue.copyWith(
        comments: [
          ...issue.comments,
          IssueComment(
            id: 'posted-${DateTime.now().millisecondsSinceEpoch}',
            author: const JiraUser(accountId: '', displayName: 'You'),
            body: getShown(),
            created: DateTime.now(),
          ),
        ],
      );
    }
  }

  Future<Issue> changeComment(
      Issue issue, IssueComment comment, Map<String, dynamic>? document) async {
    if (!mine(comment.author.accountId) || comment.id.isEmpty) {
      throw const JiraApiException('You can only change your own comments.');
    }
    if (!isMock) {
      final path =
          '/rest/api/3/issue/${Uri.encodeComponent(issue.key)}/comment/${Uri.encodeComponent(comment.id)}';
      final response = document == null
          ? await _delete(_connection!, _apiToken!, path)
          : await _put(_connection!, _apiToken!, path, {'body': document});
      _check(response);
    }
    final updated = issue.copyWith(comments: [
      for (final c in issue.comments)
        if (c.id != comment.id)
          c
        else if (document != null)
          IssueComment(
              id: c.id,
              author: c.author,
              created: c.created,
              body: extractText(document),
              document: document),
    ]);
    if (isMock) {
      _replaceMockIssue(updated);
    } else {
      _recent.remove(issue.key);
      _tickets.remove(issue.key);
      await _saveLocal(_recentKey, jsonEncode(_recent));
    }
    return updated;
  }

  Future<Issue> removeAttachment(Issue issue, Attachment file) async {
    if (!mine(file.authorId) || file.id.isEmpty) {
      throw const JiraApiException('You can only delete your own attachments.');
    }
    if (!isMock) {
      _check(await _delete(_connection!, _apiToken!,
          '/rest/api/3/attachment/${Uri.encodeComponent(file.id)}'));
    }
    _thumbnails.remove(file.id);
    postedFiles[issue.key]?.removeWhere((a) => a.id == file.id);
    final updated = issue.copyWith(
        attachments: issue.attachments.where((a) => a.id != file.id).toList());
    if (isMock) _replaceMockIssue(updated);
    return updated;
  }

  /// Tick or untick a subtask. A live subtask is a ticket of its own, so
  /// this moves it to a done status, or back to a not-done one, using a
  /// transition that needs nothing the app cannot supply.
  Future<Issue> toggleSubtask(Issue issue, Subtask subtask) async {
    final session = _connection;
    final done = !subtask.done;
    if (_connection != null && !isMock) {
      final moves = await fetchTransitions(subtask.key);
      if (session != _connection) {
        throw const JiraApiException('Session changed.');
      }
      final fits = moves.where(
        (t) => t.needs.isEmpty && t.id.isNotEmpty && t.closes == done,
      );
      // Unticking prefers To Do over any other open status.
      final move = fits.isEmpty
          ? null
          : fits.firstWhere(
              (t) => done || t.category == 'new',
              orElse: () => fits.first,
            );
      if (move == null) {
        throw JiraApiException(
          '${subtask.key} cannot be ${done ? 'ticked' : 'unticked'} from '
          'here. Open it in Jira.',
        );
      }
      final resolutions = move.resolutions.entries;
      final resolution = resolutions.isEmpty
          ? null
          : resolutions
              .firstWhere(
                (e) => e.value == 'Done',
                orElse: () => resolutions.first,
              )
              .key;
      final post = await _post(
        _connection!,
        _apiToken!,
        '/rest/api/3/issue/${Uri.encodeComponent(subtask.key)}/transitions',
        {
          'transition': {'id': move.id},
          if (resolution != null)
            'fields': {
              'resolution': {'id': resolution},
            },
        },
      );
      _check(post);
      if (session != _connection) {
        throw const JiraApiException('Session changed.');
      }
      final status = {
        'name': move.name,
        'statusCategory': {'key': move.category}
      };
      await _patchSaved(subtask.key, {'status': status});
      if (session == _connection) {
        final rows = _recent[issue.key]?['fields']['subtasks'] as List?;
        if (rows != null) {
          for (final row in rows.whereType<Map>()) {
            if (row['key'] == subtask.key) {
              (row['fields'] as Map)['status'] = status;
            }
          }
          await _patchSaved(issue.key, {'subtasks': rows});
        }
      }
    }
    final updated = issue.copyWith(
      subtasks: issue.subtasks
          .map((s) => s.key == subtask.key ? s.copyWith(done: done) : s)
          .toList(),
    );
    if (isMock) _replaceMockIssue(updated);
    return updated;
  }

  // ------------------------------------------------------------------
  // Attachments
  // ------------------------------------------------------------------

  final Map<String, Future<Uint8List>> _thumbnails = {};

  /// Full screens in memory, separate from the limited offline copies,
  /// and dropped on sign-out or when switching between sample and live.
  final Map<String, CachedTicket> _tickets = {};
  static const _ticketsKept = 20;

  /// Lets go of everything kept in memory. Android calls for this when the
  /// phone is short of memory; the next open simply reads from Jira again.
  void trimMemory() {
    _tickets.clear();
    _thumbnails.clear();
  }

  CachedTicket? cachedTicket(String key) => _tickets[key];

  void cacheTicket(String key, CachedTicket ticket) {
    _tickets.remove(key); // So the newest sit last.
    _tickets[key] = ticket;
    while (_tickets.length > _ticketsKept) {
      _tickets.remove(_tickets.keys.first);
    }
  }

  /// Send only the file confirmed by the user, without following redirects.
  Future<Attachment> uploadAttachment(
      Issue issue, String name, Uint8List bytes) async {
    final connection = _connection;
    if (connection == null) throw const JiraApiException('Not connected.');
    if (isMock) {
      final ticket = await fetchIssue(issue.key);
      final file = Attachment(
          id: 'mock-${++_sampleFileId}',
          authorId: 'sample-me',
          filename: name,
          mimeType: switch (name.split('.').last.toLowerCase()) {
            'jpg' || 'jpeg' => 'image/jpeg',
            'png' => 'image/png',
            'gif' => 'image/gif',
            'webp' => 'image/webp',
            'pdf' => 'application/pdf',
            'txt' => 'text/plain',
            'json' => 'application/json',
            _ => 'application/octet-stream'
          },
          sizeBytes: bytes.length);
      _replaceMockIssue(
          ticket.copyWith(attachments: [...ticket.attachments, file]));
      return file;
    }
    final request = http.MultipartRequest(
        'POST',
        Uri.parse(
            '${connection.baseUrl}/rest/api/3/issue/${Uri.encodeComponent(issue.key)}/attachments'))
      ..followRedirects = false
      ..headers.addAll(
          _headers(connection.email, _apiToken!)..remove('Content-Type'))
      ..headers['X-Atlassian-Token'] = 'no-check'
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: name));
    const uncertain =
        'Check Attachments before trying again. Jira may have received the file.';
    final response = await _send(
        () async => http.Response.fromStream(await _client.send(request)),
        onTimeout: uncertain,
        timeout: const Duration(seconds: 90));
    _check(response);
    final files = _decodeList(response);
    if (files.isEmpty || files.first is! Map<String, dynamic>) {
      throw const JiraApiException(uncertain);
    }
    final file = Attachment.fromJson(files.first as Map<String, dynamic>);
    if (file.id.isEmpty) throw const JiraApiException(uncertain);
    if (!file.isImage) return file;
    // mediaSingle needs the actual pixel dimensions. Read only the header.
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          return Attachment(
              id: file.id,
              authorId: file.authorId,
              filename: file.filename,
              sizeBytes: file.sizeBytes,
              mimeType: file.mimeType,
              width: descriptor.width,
              height: descriptor.height);
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } on Exception {
      return file;
    }
  }

  Future<Uint8List> fetchAttachment(String id, {bool thumbnail = false}) async {
    if (_connection == null || isMock) {
      throw const JiraApiException('Sample files have nothing to open.');
    }
    final response = await _get(
      _connection!,
      _apiToken!,
      '/rest/api/3/attachment/${thumbnail ? 'thumbnail' : 'content'}/${Uri.encodeComponent(id)}'
      '?redirect=false${thumbnail ? '&width=800&height=800' : ''}',
      accept: '*/*',
      timeout: const Duration(seconds: 90),
    );
    _check(response);
    return response.bodyBytes;
  }

  /// A small preview, fetched once per session.
  Future<Uint8List> thumbnail(String id) =>
      _thumbnails[id] ??= fetchAttachment(id, thumbnail: true).onError(
        (Object error, StackTrace stack) {
          _thumbnails.remove(id);
          Error.throwWithStackTrace(error, stack);
        },
      );

  // ------------------------------------------------------------------
  // HTTP helpers — Jira Cloud v3 only
  // ------------------------------------------------------------------

  static const _timeout = Duration(seconds: 20);
  static const _unreachable =
      'Cannot reach Jira. Check your connection and try again.';

  Map<String, String> _headers(String email, String apiToken) {
    final credentials = base64Encode(utf8.encode('$email:$apiToken'));
    return {
      'Authorization': 'Basic $credentials',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
  }

  Future<http.Response> _request(
      String method, JiraConnection connection, String token, String path,
      {Map<String, dynamic>? body, String accept = 'application/json'}) async {
    final request =
        http.Request(method, Uri.parse('${connection.baseUrl}$path'))
          ..followRedirects = false
          ..headers.addAll(_headers(connection.email, token))
          ..headers['Accept'] = accept;
    if (body != null) request.body = jsonEncode(body);
    return http.Response.fromStream(await _client.send(request));
  }

  Future<http.Response> _get(
    JiraConnection connection,
    String apiToken,
    String path, {
    String accept = 'application/json',
    Duration timeout = _timeout,
  }) =>
      _send(
        () => _request('GET', connection, apiToken, path, accept: accept),
        onTimeout: _unreachable,
        timeout: timeout,
      );

  Future<http.Response> _post(
    JiraConnection connection,
    String apiToken,
    String path,
    Map<String, dynamic> body, {
    // The request may have arrived, so do not invite a blind resend.
    String onTimeout = 'Jira did not answer in time. Your change may have been '
        'saved. Reopen the ticket to check.',
  }) =>
      _send(
        () => _request('POST', connection, apiToken, path, body: body),
        onTimeout: onTimeout,
      );

  Future<http.Response> _delete(
    JiraConnection connection,
    String apiToken,
    String path,
  ) =>
      _send(
        () => _request('DELETE', connection, apiToken, path),
        onTimeout: _unreachable,
      );

  Future<http.Response> _put(
    JiraConnection connection,
    String apiToken,
    String path,
    Map<String, dynamic> body,
  ) =>
      _send(
        () => _request('PUT', connection, apiToken, path, body: body),
        onTimeout: 'Jira did not answer in time. Your change may have been '
            'saved. Reopen the ticket to check.',
      );

  /// Turns every way a request can fail into a [JiraApiException], which
  /// is what the screens show.
  Future<http.Response> _send(
    Future<http.Response> Function() request, {
    required String onTimeout,
    Duration timeout = _timeout,
  }) async {
    try {
      return await request().timeout(timeout);
    } on TimeoutException {
      throw JiraApiException(onTimeout);
    } on http.ClientException {
      throw const JiraApiException(_unreachable);
    } on IOException {
      throw const JiraApiException(_unreachable);
    } on FormatException {
      throw const JiraApiException('Check the Jira site URL.');
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) return data;
    } on FormatException {
      // Not JSON: usually a Wi-Fi sign-in page. Reported below.
    }
    throw const JiraApiException(
      'Jira sent an unreadable reply. Check your connection and site URL.',
    );
  }

  List<dynamic> _decodeList(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is List) return data;
    } on FormatException {
      // Not JSON, as in [_decode].
    }
    throw const JiraApiException(
      'Jira sent an unreadable reply. Check your connection and site URL.',
    );
  }

  void _check(http.Response response) {
    if (response.statusCode == 401) {
      throw const JiraApiException(
        'Jira no longer accepts your API token. Sign in again.',
        401,
      );
    }
    if (response.statusCode == 403) {
      throw JiraApiException(
        _jiraReason(response.body) ?? 'You do not have permission for this.',
        403,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw JiraApiException(
        _jiraReason(response.body) ??
            'Jira request failed (${response.statusCode}).',
        response.statusCode,
      );
    }
  }

  /// Jira's own explanation of a failed request, if it sent one.
  String? _jiraReason(String body) {
    try {
      final data = jsonDecode(body);
      if (data is! Map) return null;
      final messages = data['errorMessages'];
      final errors = data['errors'];
      final reasons = [
        if (messages is List) ...messages,
        if (errors is Map) ...errors.values,
      ];
      return reasons.isEmpty ? null : reasons.join('\n');
    } on FormatException {
      return null;
    }
  }

  void _replaceMockIssue(Issue updated) {
    final list = _mockIssues;
    if (list == null) return;
    final index = list.indexWhere((i) => i.key == updated.key);
    if (index >= 0) list[index] = updated;
  }
}
