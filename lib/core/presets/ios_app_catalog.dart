/// Represents an installed/launchable app on Android (packageName) or iOS (urlScheme).
class InstalledAppInfo {
  const InstalledAppInfo({
    required this.name,
    required this.identifier,
    this.iconBase64,
  });

  final String name;

  /// Android packageName (e.g. `com.spotify.music`) or iOS URL scheme (e.g. `spotify://`).
  final String identifier;
  final String? iconBase64;
}

/// Curated iOS app URL schemes probed via `UIApplication.shared.canOpenURL`.
const List<Map<String, String>> kIosAppCatalog = [
  {'name': 'Safari', 'scheme': 'https://'},
  {'name': 'Messages', 'scheme': 'sms:'},
  {'name': 'Phone', 'scheme': 'tel:'},
  {'name': 'Mail', 'scheme': 'mailto:'},
  {'name': 'Apple Maps', 'scheme': 'maps://'},
  {'name': 'Notes', 'scheme': 'mobilenotes://'},
  {'name': 'Calendar', 'scheme': 'calshow://'},
  {'name': 'Shortcuts', 'scheme': 'shortcuts://'},
  {'name': 'Settings', 'scheme': 'app-settings:'},
  {'name': 'Photos', 'scheme': 'photos-redirect://'},
  {'name': 'Music', 'scheme': 'music://'},
  {'name': 'Spotify', 'scheme': 'spotify://'},
  {'name': 'YouTube', 'scheme': 'youtube://'},
  {'name': 'WhatsApp', 'scheme': 'whatsapp://'},
  {'name': 'Telegram', 'scheme': 'tg://'},
  {'name': 'Instagram', 'scheme': 'instagram://'},
  {'name': 'X (Twitter)', 'scheme': 'twitter://'},
  {'name': 'Gmail', 'scheme': 'googlegmail://'},
  {'name': 'Google Maps', 'scheme': 'comgooglemaps://'},
  {'name': 'Slack', 'scheme': 'slack://'},
  {'name': 'Discord', 'scheme': 'discord://'},
  {'name': 'Notion', 'scheme': 'notion://'},
];
