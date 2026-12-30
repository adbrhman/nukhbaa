// NKegr15
/// The 16 bytes at [start] (`uuid_send`) in the lower-case text form the
/// database uses.
String packedUuidAt(List<int> bytes, int start) {
  final text = StringBuffer();
  for (var i = 0; i < 16; i++) {
    if (i == 4 || i == 6 || i == 8 || i == 10) {
      text.write('-');
    }
    text.write(bytes[start + i].toRadixString(16).padLeft(2, '0'));
  }
  return text.toString();
}
