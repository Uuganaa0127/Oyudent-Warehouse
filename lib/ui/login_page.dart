part of '../main.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool showPassword = false;
  bool loginBusy = false;
  bool checking = false;
  String? connection;
  bool reachable = false;

  Future<void> _checkConnection() async {
    if (checking || loginBusy) return;
    setState(() {
      checking = true;
      connection = null;
      loginError = null;
    });
    var ok = false;
    String message;
    try {
      // Exercise the same browser preflight as protected GETs, without credentials.
      final response = await http
          .get(
            Uri.parse('${OyudentApi.baseUrl}/admin-user/info'),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': '',
            },
          )
          .timeout(const Duration(seconds: 12));
      final status = response.statusCode;
      // The protected endpoint normally returns an empty 401 before sign-in.
      ok =
          status == 401 ||
          (status == 200 && response.body.trimLeft().startsWith('{'));
      message = ok
          ? 'Oyudent API холбогдлоо. Нэвтэрнэ үү.'
          : 'Oyudent API · HTTP $status. Дахин шалгана уу.';
    } on TimeoutException {
      message = 'Oyudent API хариу өгсөнгүй. Дахин оролдоно уу.';
    } catch (_) {
      message = 'Хөтчөөс Oyudent API руу холбогдож чадсангүй. Серверийн хандалтын тохиргоог шалгана уу.';
    }
    if (mounted)
      setState(() {
        checking = false;
        reachable = ok;
        if (!loginBusy) connection = message;
      });
  }

  String? loginError;
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();

  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (loginBusy) return;
    final username = usernameController.text.trim();
    final password = passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => loginError = 'Нэвтрэх нэр, нууц үгээ оруулна уу.');
      return;
    }
    setState(() {
      loginBusy = true;
      connection = null;
      loginError = null;
    });
    try {
      final response = await http
          .post(
            Uri.parse('${OyudentApi.baseUrl}/admin-user/login'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'username': username, 'password': password}),
          )
          .timeout(const Duration(seconds: 30));
      final decoded = _decodeResponse(response);
      final payload = decoded['data'];
      final accessToken = payload is String
          ? payload
          : payload is Map
          ? (payload['accessToken'] ??
                    payload['access_token'] ??
                    payload['token'])
                ?.toString()
          : null;
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          accessToken == null ||
          accessToken.isEmpty) {
        throw Exception(_apiMessage(decoded, response.statusCode));
      }

      final userResponse = await http
          .get(
            Uri.parse('${OyudentApi.baseUrl}/admin-user/info'),
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 30));
      final userDecoded = _decodeResponse(userResponse);
      if (userResponse.statusCode < 200 || userResponse.statusCode >= 300) {
        throw Exception(_apiMessage(userDecoded, userResponse.statusCode));
      }
      final userData = userDecoded['data'];
      final userMap = userData is Map
          ? Map<String, dynamic>.from(userData)
          : <String, dynamic>{};
      final displayName =
          (userMap['name'] ??
                  userMap['username'] ??
                  userMap['email'] ??
                  username)
              .toString();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => WarehouseHome(
            token: accessToken,
            countAccess: CountAccess.fromUser(userMap),
            userName: displayName,
            userId: (userMap["id"] ?? username).toString(),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          loginError = switch (error) {
            TimeoutException() =>
              'Нэвтрэх хүсэлтийн хугацаа дууслаа. Дахин оролдоно уу.',
            SocketException() || http.ClientException() =>
              OyudentApi.warehouseServer
                  ? 'Агуулахын дотоод сервертэй холбогдож чадсангүй. Сервер ажиллаж байгаа эсэхийг шалгана уу.'
                  : 'Хөтчөөс Oyudent API руу холбогдож чадсангүй. Холболтоо шалгана уу.',
            _ => '$error'.replaceFirst('Exception: ', ''),
          };
        });
      }
    } finally {
      if (mounted) setState(() => loginBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [deepSpace, deepSpaceMid, Color(0xFFF2F0F8)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final wide = bounds.maxWidth >= 820;
          final form = Container(
            padding: EdgeInsets.all(wide ? 36 : 24),
            color: Colors.white,
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!wide) ...[
                    const _WarehouseBrand(),
                    const SizedBox(height: 30),
                  ],
                  Text(
                    'Агуулахад нэвтрэх',
                    style: TextStyle(
                      fontSize: 26,
                      letterSpacing: -1.3,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const _FieldLabel('Цахим шуудан эсвэл нэвтрэх нэр'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: usernameController,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,

                    decoration: InputDecoration(
                      hintText: 'name@company.com',
                      prefixIcon: Icon(Icons.person_outline, size: 19),
                    ),
                  ),
                  const SizedBox(height: 19),
                  const _FieldLabel('Нууц үг'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: passwordController,
                    autofillHints: const [AutofillHints.password],
                    obscureText: !showPassword,
                    onSubmitted: (_) => _login(),
                    decoration: InputDecoration(
                      hintText: 'Нууц үгээ оруулна уу',
                      prefixIcon: const Icon(Icons.lock_outline, size: 19),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => showPassword = !showPassword),
                        icon: Icon(
                          showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  if (loginError != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: errorSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        loginError!,
                        style: const TextStyle(color: errorInk, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 49,
                    child: FilledButton(
                      onPressed: loginBusy ? null : _login,
                      style: FilledButton.styleFrom(
                        backgroundColor: green,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: loginBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: deepSpace,
                              ),
                            )
                          : const Text(
                              'Нэвтрэх',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Center(
                    child: Text(
                      'admin.oyudent.com бүртгэлээрээ нэвтэрнэ үү',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                  if (pcAvailable)
                    Center(
                      child: TextButton.icon(
                        onPressed: loginBusy
                            ? null
                            : () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const _OfflineProducts(),
                                ),
                              ),
                        icon: const Icon(Icons.offline_bolt_outlined, size: 18),
                        label: const Text('Бараа · Офлайн ажиллах'),
                      ),
                    ),
                  const Center(child: _VersionButton()),
                  if (!OyudentApi.warehouseServer) ...[
                    Center(
                      child: TextButton.icon(
                        onPressed: checking || loginBusy
                            ? null
                            : _checkConnection,
                        icon: Icon(
                          checking ? Icons.sync : Icons.network_check,
                          size: 17,
                        ),
                        label: Text(
                          checking ? 'Шалгаж байна…' : 'Холболт шалгах',
                        ),
                      ),
                    ),
                    if (connection != null)
                      Center(
                        child: Text(
                          connection!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: reachable ? green : errorInk,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );

          final fields = Center(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 470),
                child: form,
              ),
            ),
          );
          return ColoredBox(
            color: Colors.white,
            child: SafeArea(
              child: Row(
                children: [
                  if (wide)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_railColor, Color(0xff086552)],
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.all(32),
                              child: _WarehouseBrand(dark: true),
                            ),
                            const Expanded(
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: 1.25,
                                  child: CustomPaint(
                                    painter: _WarehouseIllustration(),
                                  ),
                                ),
                              ),
                            ),
                            if (bounds.maxHeight > 480)
                              const Padding(
                                padding: EdgeInsets.fromLTRB(36, 16, 36, 36),
                                child: Text(
                                  'Агуулахын удирдлага',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 32,
                                    letterSpacing: -1,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(child: fields),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
