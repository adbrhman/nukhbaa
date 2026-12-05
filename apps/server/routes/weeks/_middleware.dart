import 'package:dart_frog/dart_frog.dart';
import 'package:server/http/bearer_auth.dart';

// NK418c1_02
/// Guards the `/weeks` subtree with bearer authentication: the champions of
/// the weeks and a week's board are shown to every signed-in player, like the
/// month's, and to nobody else.
Handler middleware(Handler handler) {
  return handler.use(bearerAuth());
}
