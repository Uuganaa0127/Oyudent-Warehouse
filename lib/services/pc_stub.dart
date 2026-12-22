// The packaged Windows host embeds the web build. Native mobile builds have no PC service.
bool get pcAvailable => false;
Future<String?> openPC(bool signedIn) async => null;
