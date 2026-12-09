enum AppIcon {
  iconChristmas(
    "Christmas",
    "IconChristmas",
    "assets/launcher_icon/icon-christmas.png",
  ),
  iconGreen("Default", "IconGreen", "assets/launcher_icon/icon-green.png"),
  iconLight("Light", "IconLight", "assets/launcher_icon/icon-light.png"),
  iconDark("Dark", "IconDark", "assets/launcher_icon/icon-dark.png"),
  iconOG("OG", "IconOG", "assets/launcher_icon/icon-og.png"),
  iconDuckyHuggingE(
    "Ducky",
    "IconDuckyHuggingE",
    "assets/launcher_icon/icon-ducky-hugging-e.png",
  );

  final String name;
  final String id;
  final String path;
  const AppIcon(this.name, this.id, this.path);
}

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
