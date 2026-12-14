/// A search saved in Jira: a name for a piece of JQL. Starred ones are
/// Jira's "favourite filters".
class SavedFilter {
  const SavedFilter({
    required this.id,
    required this.name,
    required this.jql,
    this.owner = '',
    this.starred = false,
  });

  factory SavedFilter.fromJson(Map<String, dynamic> json) => SavedFilter(
        id: '${json['id']}',
        name: json['name'] as String? ?? '',
        jql: json['jql'] as String? ?? '',
        owner: (json['owner'] as Map?)?['displayName'] as String? ?? '',
        starred: json['favourite'] == true,
      );

  final String id;
  final String name;
  final String jql;

  /// Whose filter it is, by display name.
  final String owner;
  final bool starred;

  SavedFilter copyWith({bool? starred}) => SavedFilter(
        id: id,
        name: name,
        jql: jql,
        owner: owner,
        starred: starred ?? this.starred,
      );
}
