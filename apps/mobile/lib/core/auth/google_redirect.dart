/// The pure half of the web's Google sign-in (NKgac02): the address the page
/// leaves for, and the answer read off the fragment it comes back with.
library;

/// Google's sign-in page, asking for an ID token back in the fragment.
Uri googleAuthorizeUri({
  required String clientId,
  required Uri redirectUri,
  required String hashedNonce,
  required String state,
}) => Uri.https('accounts.google.com', '/o/oauth2/v2/auth', <String, String>{
  'client_id': clientId,
  'redirect_uri': redirectUri.toString(),
  'response_type': 'id_token',
  'scope': 'openid email profile',
  'nonce': hashedNonce,
  'state': state,
  'prompt': 'select_account',
  'hl': 'ar',
});

/// The ID token in [fragment] when it answers the request sent with [state];
/// null for a refusal, another request's answer or any other fragment.
String? googleIdTokenFrom(String fragment, {required String state}) {
  final Map<String, String> answer;
  try {
    answer = Uri.splitQueryString(fragment);
  } on Object {
    return null;
  }
  if (answer['state'] != state) return null;
  final String? token = answer['id_token'];
  return token == null || token.isEmpty ? null : token;
}
