class GenreOption {
  const GenreOption({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  factory GenreOption.fromMap(Map<String, dynamic> map) {
    return GenreOption(
      id: (map['genre_id'] ?? map['id'] ?? '').toString(),
      name: (map['name'] ?? map['title'] ?? '').toString(),
    );
  }
}

class CountryOption {
  const CountryOption({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  factory CountryOption.fromMap(Map<String, dynamic> map) {
    return CountryOption(
      id: (map['country_id'] ?? map['id'] ?? '').toString(),
      name: (map['name'] ?? map['title'] ?? '').toString(),
    );
  }
}

class FilterOptionsData {
  const FilterOptionsData({
    required this.genres,
    required this.countries,
  });

  final List<GenreOption> genres;
  final List<CountryOption> countries;
}
