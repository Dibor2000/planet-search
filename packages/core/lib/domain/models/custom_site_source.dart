import 'package:meta/meta.dart';

/// User-configured external website or search endpoint for patent/prior-art queries.
@immutable
class CustomSiteSource {
  const CustomSiteSource({
    required this.id,
    required this.name,
    required this.urlTemplate,
    this.enabled = true,
  });

  factory CustomSiteSource.fromJson(Map<String, dynamic> json) {
    return CustomSiteSource(
      id: json['id'] as String,
      name: json['name'] as String,
      urlTemplate: json['urlTemplate'] as String,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  final String id;
  final String name;
  final String urlTemplate;
  final bool enabled;

  CustomSiteSource copyWith({
    String? id,
    String? name,
    String? urlTemplate,
    bool? enabled,
  }) {
    return CustomSiteSource(
      id: id ?? this.id,
      name: name ?? this.name,
      urlTemplate: urlTemplate ?? this.urlTemplate,
      enabled: enabled ?? this.enabled,
    );
  }

  /// Builds a search [Uri] by replacing `{query}` with
  /// `Uri.encodeQueryComponent(query)`, or appending a `q` query parameter
  /// when `{query}` is absent from [urlTemplate].
  Uri buildSearchUri(String query) {
    final trimmedTemplate = urlTemplate.trim();
    if (trimmedTemplate.contains('{query}')) {
      final encoded = Uri.encodeQueryComponent(query);
      return Uri.parse(trimmedTemplate.replaceAll('{query}', encoded));
    }

    final baseUri = Uri.parse(trimmedTemplate);
    final updatedParams = Map<String, dynamic>.from(baseUri.queryParametersAll);
    updatedParams['q'] = query;
    return baseUri.replace(queryParameters: updatedParams);
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'urlTemplate': urlTemplate,
      'enabled': enabled,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CustomSiteSource &&
        other.id == id &&
        other.name == name &&
        other.urlTemplate == urlTemplate &&
        other.enabled == enabled;
  }

  @override
  int get hashCode => Object.hash(id, name, urlTemplate, enabled);
}
