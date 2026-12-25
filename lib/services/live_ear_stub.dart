/// On the web the browser itself plays the long answer.
class LiveEar {
  static Future<Uri?> open(String from, {bool quick = false}) async => Uri.parse(from);
  static Future<void> close() async {}
}
