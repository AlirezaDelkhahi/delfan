class SearchQuery {
  const SearchQuery({
    this.query = '',
    this.mediaType = '',
    this.dub = '',
    this.genre = '',
    this.country = '',
    this.imdb = '',
    this.sortBy = '',
    this.yearFrom = '',
    this.yearTo = '',
    this.stateSerie = '',
    this.exact = false,
    this.page = 1,
  });

  final String query;
  final String mediaType;
  final String dub;
  final String genre;
  final String country;
  final String imdb;
  final String sortBy;
  final String yearFrom;
  final String yearTo;
  final String stateSerie;
  final bool exact;
  final int page;

  SearchQuery copyWith({
    String? query,
    String? mediaType,
    String? dub,
    String? genre,
    String? country,
    String? imdb,
    String? sortBy,
    String? yearFrom,
    String? yearTo,
    String? stateSerie,
    bool? exact,
    int? page,
  }) {
    return SearchQuery(
      query: query ?? this.query,
      mediaType: mediaType ?? this.mediaType,
      dub: dub ?? this.dub,
      genre: genre ?? this.genre,
      country: country ?? this.country,
      imdb: imdb ?? this.imdb,
      sortBy: sortBy ?? this.sortBy,
      yearFrom: yearFrom ?? this.yearFrom,
      yearTo: yearTo ?? this.yearTo,
      stateSerie: stateSerie ?? this.stateSerie,
      exact: exact ?? this.exact,
      page: page ?? this.page,
    );
  }
}
