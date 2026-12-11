/// App settings, passed at build time with --dart-define.
///
///   flutter run --dart-define=API_BASE_URL=https://api.yoursite.com
///   flutter run --dart-define=DEV_AUTH=true   (testing only: server address switch)
class AppConfig {
  /// Backend address. Android emulator reaches your computer at 10.0.2.2.
  static const defaultApiBaseUrl = String.fromEnvironment('API_BASE_URL',
      defaultValue: 'https://kalyanam-api-86up.onrender.com');

  /// The address in use. Test builds (DEV_AUTH) can change it on the login
  /// screen, e.g. to http://192.168.1.5:4000 to reach a backend on your computer.
  static String apiBaseUrl = defaultApiBaseUrl;
  static const serverKey =
      'server_address_v2'; // v2: ignore addresses saved by the Wi-Fi test build

  /// Test builds only: shows the server address switch on the login screen.
  static const devAuth = bool.fromEnvironment('DEV_AUTH', defaultValue: false);

  /// Country code added in front of 10-digit numbers.
  static const defaultCountryCode = '+91';

  static const appName = 'Two Hearts';
}
