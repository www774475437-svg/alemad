/// App-wide links and the build number injected by GitHub Actions.
class AppConfig {
  static const owner = 'www774475437-svg';
  static const repo = 'alemad';

  /// The sheikh's own address: the only one that people see in what is shared.
  static const siteUrl = 'https://alemad-auw.pages.dev/';

  /// Store links.
  static const playStoreUrl = 'https://play.google.com/store/apps/details?id=com.alemad.alemad';

  /// التطبيق منشور في جوجل بلاي، فكل أزرار «تحميل التطبيق» تفتح صفحته هناك (لا ملف APK).
  static const apkUrl = playStoreUrl;
  static const appStoreUrl = '';

  /// The app's place at Apple: its number asks for the newest copy, its page updates and rates.
  static const appStoreId = '6840906398';
  static const appStorePage = 'https://apps.apple.com/app/id$appStoreId';

  static const latestReleaseApi = 'https://api.github.com/repos/$owner/$repo/releases/latest';

  /// Set at build time: --dart-define=BUILD_NUMBER=<run number>.
  static const buildNumber = int.fromEnvironment('BUILD_NUMBER', defaultValue: 0);
  /// The copy published on Google Play: Play updates it, so no APK update notices.
  static const fromPlay = bool.fromEnvironment('PLAY');

  static const version = '2.4.2';

  /// Short link: channel answers are «…/#/a/<number>».
  /// One link for every phone: opens the broadcast in the app, or the phone's own store, or the site.
  static const liveLink = '${siteUrl}live';
  static const appLink = '${siteUrl}app';

  /// One broadcast: the room while it is on, and its recording afterwards.
  static String recLink(String id) => '$liveLink?r=$id';

  static String fatwaLink(String id) =>
      id.startsWith('tg-') ? '$siteUrl#/a/${id.substring(3)}' : '$siteUrl#/fatwa/$id';

  /// The answer id a route points to, or null.
  static String? idFromRoute(String route) {
    if (route.startsWith('/a/')) return 'tg-${route.substring(3)}';
    if (route.startsWith('/fatwa/')) return Uri.decodeComponent(route.substring(7));
    return null;
  }
}
