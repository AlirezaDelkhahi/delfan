class UserSession {
  const UserSession({
    required this.loggedIn,
    this.userName = '',
    this.name = '',
    this.steteAccount = '',
    this.tosal = '',
    this.languegTitleMovies = '',
    this.unselectedGenres = '',
    this.unselectedCountryes = '',
    this.msg = '',
    this.baseUrl = '',
    this.androidId = '',
  });

  final bool loggedIn;
  final String userName;
  final String name;
  final String steteAccount;
  final String tosal;
  final String languegTitleMovies;
  final String unselectedGenres;
  final String unselectedCountryes;
  final String msg;
  final String baseUrl;
  final String androidId;

  bool get isVip => loggedIn && steteAccount == 'T';

  UserSession copyWith({
    bool? loggedIn,
    String? userName,
    String? name,
    String? steteAccount,
    String? tosal,
    String? languegTitleMovies,
    String? unselectedGenres,
    String? unselectedCountryes,
    String? msg,
    String? baseUrl,
    String? androidId,
  }) {
    return UserSession(
      loggedIn: loggedIn ?? this.loggedIn,
      userName: userName ?? this.userName,
      name: name ?? this.name,
      steteAccount: steteAccount ?? this.steteAccount,
      tosal: tosal ?? this.tosal,
      languegTitleMovies: languegTitleMovies ?? this.languegTitleMovies,
      unselectedGenres: unselectedGenres ?? this.unselectedGenres,
      unselectedCountryes: unselectedCountryes ?? this.unselectedCountryes,
      msg: msg ?? this.msg,
      baseUrl: baseUrl ?? this.baseUrl,
      androidId: androidId ?? this.androidId,
    );
  }
}
