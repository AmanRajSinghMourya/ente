const christmasAppIconId = "IconChristmas";

enum ChristmasIconPeriod {
  preview,
  holiday;

  static ChristmasIconPeriod? active(
    DateTime time, {
    required bool internalUser,
  }) {
    final date = time.toLocal();
    if (date.year != 2026 || date.month != 12) {
      return null;
    }
    return switch (date.day) {
      11 || 12 when internalUser => preview,
      >= 25 && <= 27 when internalUser => holiday,
      _ => null,
    };
  }
}
