import 'package:flutter/painting.dart';

import '../../l10n/l10n.dart';

/// What moves over the splash.
enum Drift { snow, petals, bubbles, leaves, stars, confetti }

/// The logo with its colours, for a season or a holiday. The pictures are drawn
/// by design/logo/logo.py; the names and the colours are the same there.
enum Look {
  winter(Color(0xFF3A6EA8), Color(0xFF16305A), Drift.snow),
  spring(Color(0xFF4FA583), Color(0xFF1D5B48), Drift.petals),
  summer(Color(0xFF2BA9BF), Color(0xFF0D5F78), Drift.bubbles),
  autumn(Color(0xFFC46A34), Color(0xFF6B2C18), Drift.leaves),
  newYear(Color(0xFFA8283A), Color(0xFF4A0E1C), Drift.snow, 'new_year'),
  women(Color(0xFFBE5C97), Color(0xFF652356), Drift.petals),
  navruz(Color(0xFF6DAA3C), Color(0xFF1F6338), Drift.petals),
  hayit(Color(0xFF17705F), Color(0xFF062F2C), Drift.stars),
  independence(Color(0xFF2C9BD6), Color(0xFF0B4F86), Drift.confetti);

  const Look(this.top, this.bottom, this.drift, [this._file]);

  final Color top;
  final Color bottom;
  final Drift drift;
  final String? _file;

  /// Of the picture, the icon and the splash of Android.
  String get id => _file ?? name;

  /// The splash of Android has one colour. Ours begins with the same.
  Color get middle => Color.fromARGB(
    255,
    _between(top.r, bottom.r),
    _between(top.g, bottom.g),
    _between(top.b, bottom.b),
  );

  static int _between(double a, double b) =>
      ((a * 255).round() + (b * 255).round()) ~/ 2;

  static Look ofSeason(int month) => switch (month) {
    12 || 1 || 2 => winter,
    3 || 4 || 5 => spring,
    6 || 7 || 8 => summer,
    _ => autumn,
  };
}

enum Holiday {
  newYear,
  defenders,
  women,
  navruz,
  memory,
  independence,
  teachers,
  constitution,
  ramadan,
  kurban;

  String greetingIn(AppLocalizations l10n) => switch (this) {
    newYear => l10n.greetingNewYear,
    defenders => l10n.greetingDefenders,
    women => l10n.greetingWomen,
    navruz => l10n.greetingNavruz,
    memory => l10n.greetingMemory,
    independence => l10n.greetingIndependence,
    teachers => l10n.greetingTeachers,
    constitution => l10n.greetingConstitution,
    ramadan => l10n.greetingRamadan,
    kurban => l10n.greetingKurban,
  };
}

/// How the app looks on one day, with a greeting on a holiday.
typedef Occasion = ({Look look, Holiday? holiday});

Occasion occasionOn(DateTime day) {
  final (month, date) = (day.month, day.day);
  final season = Look.ofSeason(month);
  // Hayit moves through the year, so it may meet another holiday.
  if (_hayitOn(day) case final holiday?) {
    return (look: Look.hayit, holiday: holiday);
  }
  return switch ((month, date)) {
    (12, >= 24) || (1, <= 7) => (look: Look.newYear, holiday: Holiday.newYear),
    (1, 14) => (look: season, holiday: Holiday.defenders),
    (3, 7 || 8) => (look: Look.women, holiday: Holiday.women),
    (3, >= 20 && <= 23) => (look: Look.navruz, holiday: Holiday.navruz),
    (5, 9) => (look: season, holiday: Holiday.memory),
    (8, 31) ||
    (9, 1 || 2) => (look: Look.independence, holiday: Holiday.independence),
    (10, 1) => (look: season, holiday: Holiday.teachers),
    (12, 8) => (look: Look.independence, holiday: Holiday.constitution),
    _ => (look: season, holiday: null),
  };
}

/// Each hayit is three days long. The new moon decides about the first one, so
/// the calculated day may be one too early or too late.
Holiday? _hayitOn(DateTime day) => switch (islamicDate(day)) {
  (month: 10, day: <= 3) => Holiday.ramadan,
  (month: 12, day: >= 10 && <= 12) => Holiday.kurban,
  _ => null,
};

/// By the calculated Islamic calendar: 30 years have 10631 days.
({int month, int day}) islamicDate(DateTime day) {
  final julianDay =
      DateTime.utc(
        day.year,
        day.month,
        day.day,
      ).difference(DateTime.utc(1970)).inDays +
      2440588;
  var rest = julianDay - 1948440 + 10632;
  rest = rest - 10631 * ((rest - 1) ~/ 10631) + 354;
  final year =
      ((10985 - rest) ~/ 5316) * ((50 * rest) ~/ 17719) +
      (rest ~/ 5670) * ((43 * rest) ~/ 15238);
  rest =
      rest -
      ((30 - year) ~/ 15) * ((17719 * year) ~/ 50) -
      (year ~/ 16) * ((15238 * year) ~/ 43) +
      29;
  final month = (24 * rest) ~/ 709;
  return (month: month, day: rest - (709 * month) ~/ 24);
}
