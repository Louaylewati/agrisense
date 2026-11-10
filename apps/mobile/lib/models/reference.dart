/// A crop the backend knows (`/api/crops/`).
class Crop {
  const Crop({required this.id, required this.name});

  final int id;
  final String name;

  factory Crop.fromJson(Map<String, dynamic> json) => Crop(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
      );
}

/// A region the backend knows (`/api/regions/`).
class Region {
  const Region({required this.id, required this.name, required this.country});

  final int id;
  final String name;
  final String country;

  String get label => country.isEmpty ? name : '$name, $country';

  factory Region.fromJson(Map<String, dynamic> json) => Region(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        country: json['country'] as String? ?? '',
      );
}
