import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/di/injection.dart';
import '../../core/network/api_environment_service.dart';
import 'cubit/session_cubit.dart';
import 'cubit/session_state.dart';

import '../../core/theme/app_colors.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();
  final _environmentService = getIt<ApiEnvironmentService>();

  bool _showLoginForm = false;
  bool _leadSent = false;
  int _logoTapCount = 0;

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    context.read<SessionCubit>().login(
      login: _loginController.text,
      password: _passwordController.text,
    );
  }

  Future<void> _openRegistration() async {
    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) => LeadRegistrationPage(baseUrl: _environmentService.baseUrl),
      ),
    );

    if (!mounted || completed != true) {
      return;
    }

    setState(() => _leadSent = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Заявка успешно отправлена. Скоро менеджер свяжется с вами',
        ),
      ),
    );
  }

  Future<void> _handleLogoTap() async {
    _logoTapCount += 1;
    if (_logoTapCount < 7) {
      return;
    }

    _logoTapCount = 0;
    final selected = await showModalBottomSheet<ApiEnvironment>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (context) {
        final current = _environmentService.current;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'API окружение',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  _environmentService.baseUrl,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF66766D),
                  ),
                ),
                const SizedBox(height: 12),
                for (final environment in ApiEnvironment.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(environment.label),
                    subtitle: Text(environment.baseUrl),
                    trailing:
                        current == environment
                            ? const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF1E88E5),
                            )
                            : null,
                    onTap: () => Navigator.of(context).pop(environment),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null) {
      return;
    }

    await _environmentService.setEnvironment(selected);
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('API: ${selected.label} (${selected.baseUrl})')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(color: AppColors.backgroundGray),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.shadowDark,
                        blurRadius: 20,
                        offset: Offset(0, 8),
                      ),
                      BoxShadow(
                        color: AppColors.shadowLight,
                        blurRadius: 40,
                        offset: Offset(0, 16),
                      ),
                    ],
                  ),
                  child: BlocBuilder<SessionCubit, SessionState>(
                    builder: (context, state) {
                      final isLoading =
                          state.status == SessionStatus.authenticating;

                      return AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child:
                            _showLoginForm
                                ? _buildLoginForm(context, state, isLoading)
                                : _buildEntryActions(context),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEntryActions(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      key: const ValueKey('auth-entry'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: Center(
            child: GestureDetector(
              onTap: _handleLogoTap,
              child: SvgPicture.asset('assets/icons/leemonbl.svg', height: 35),
            ),
          ),
        ),
        const SizedBox(height: 8),

        if (_leadSent) ...[
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF6EF),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              'Заявка успешно отправлена. Скоро менеджер свяжется с вами',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF1E6B3A),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _openRegistration,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('Регистрация'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => setState(() => _showLoginForm = true),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('Войти'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginForm(
    BuildContext context,
    SessionState state,
    bool isLoading,
  ) {
    final theme = Theme.of(context);

    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey('login-form'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: GestureDetector(
              onTap: _handleLogoTap,
              child: SvgPicture.asset('assets/icons/leemonbl.svg', height: 35),
            ),
          ),

          const SizedBox(height: 8),

          const SizedBox(height: 28),
          _LabeledField(
            label: 'Email или телефон',
            child: TextFormField(
              controller: _loginController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              inputFormatters: const [_DirectorLoginInputFormatter()],
              decoration: const InputDecoration(
                hintText: 'director@example.com или +7 (777) 777 - 77 - 77',
              ),
              validator: (value) {
                final login = value?.trim() ?? '';
                if (login.isEmpty) {
                  return 'Введите email или телефон';
                }
                if (_looksLikeEmail(login)) {
                  return null;
                }
                if (_phoneDigits(login).length >= 10) {
                  return null;
                }
                return 'Введите корректный email или телефон';
              },
            ),
          ),
          const SizedBox(height: 16),
          _LabeledField(
            label: 'Пароль',
            child: TextFormField(
              controller: _passwordController,
              obscureText: true,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(hintText: 'Введите пароль'),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Введите пароль';
                }
                if (value.length < 4) {
                  return 'Слишком короткий пароль';
                }
                return null;
              },
            ),
          ),
          if (state.errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1ED),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                state.errorMessage!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF8A3A27),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: isLoading ? null : _submit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child:
                    isLoading
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                        : const Text('Войти'),
              ),
            ),
          ),
          SizedBox(height: 5),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed:
                  isLoading
                      ? null
                      : () => setState(() => _showLoginForm = false),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child:
                    isLoading
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                        : const Text('На главную'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectorLoginInputFormatter extends TextInputFormatter {
  const _DirectorLoginInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.contains('@') || RegExp(r'[a-zA-Z]').hasMatch(text)) {
      return newValue;
    }

    final digits = _phoneDigits(text);
    if (digits.isEmpty) {
      return newValue;
    }
    final isDeleting = newValue.text.length < oldValue.text.length;
    if (isDeleting && _normalizePhoneDigits(digits).length <= 1) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    if (isDeleting && digits == _phoneDigits(oldValue.text)) {
      final oldDigits = _phoneDigits(oldValue.text);
      if (oldDigits.length <= 1) {
        return const TextEditingValue(
          text: '',
          selection: TextSelection.collapsed(offset: 0),
        );
      }
      final normalized = _normalizePhoneDigits(
        oldDigits.substring(0, oldDigits.length - 1),
      );
      final formatted = _formatKazakhstanPhone(normalized);
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }

    final normalized = _normalizePhoneDigits(digits);
    final formatted = _formatKazakhstanPhone(normalized);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

bool _looksLikeEmail(String value) {
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);
}

String _phoneDigits(String value) => value.replaceAll(RegExp(r'\D'), '');

String _normalizePhoneDigits(String digits) {
  if (digits.startsWith('8')) {
    return '7${digits.substring(1)}';
  }
  if (!digits.startsWith('7')) {
    return '7$digits';
  }
  return digits;
}

String _formatKazakhstanPhone(String digits) {
  final limited = digits.length > 11 ? digits.substring(0, 11) : digits;
  final buffer = StringBuffer('+7');
  final rest = limited.length > 1 ? limited.substring(1) : '';

  if (rest.isEmpty) {
    return buffer.toString();
  }

  buffer.write(' (');
  buffer.write(rest.substring(0, rest.length < 3 ? rest.length : 3));
  if (rest.length < 3) {
    return buffer.toString();
  }

  buffer.write(')');
  if (rest.length > 3) {
    buffer.write(' ');
    buffer.write(rest.substring(3, rest.length < 6 ? rest.length : 6));
  }
  if (rest.length > 6) {
    buffer.write(' - ');
    buffer.write(rest.substring(6, rest.length < 8 ? rest.length : 8));
  }
  if (rest.length > 8) {
    buffer.write(' - ');
    buffer.write(rest.substring(8, rest.length < 10 ? rest.length : 10));
  }
  return buffer.toString();
}

class LeadRegistrationPage extends StatefulWidget {
  const LeadRegistrationPage({super.key, required this.baseUrl});

  final String baseUrl;

  @override
  State<LeadRegistrationPage> createState() => _LeadRegistrationPageState();
}

class _LeadRegistrationPageState extends State<LeadRegistrationPage> {
  late final WebViewController _controller;
  var _progress = 0;
  var _completed = false;

  @override
  void initState() {
    super.initState();
    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setNavigationDelegate(
            NavigationDelegate(
              onProgress: (progress) => setState(() => _progress = progress),
              onNavigationRequest: (request) {
                if (_isThankYouUrl(request.url)) {
                  _finishRegistration();
                  return NavigationDecision.prevent;
                }
                return NavigationDecision.navigate;
              },
              onPageStarted: (url) {
                if (_isThankYouUrl(url)) {
                  _finishRegistration();
                }
              },
            ),
          )
          ..loadRequest(_leadUri());
  }

  Uri _leadUri() {
    return Uri.parse(widget.baseUrl).resolve('/lead');
  }

  bool _isThankYouUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri?.path == '/lead/thank-you';
  }

  void _finishRegistration() {
    if (_completed || !mounted) {
      return;
    }
    _completed = true;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: 52,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text('Регистрация'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child:
              _progress < 100
                  ? LinearProgressIndicator(
                    value: _progress / 100,
                    minHeight: 2,
                    color: AppColors.primary,
                    backgroundColor: const Color(0xFFE5E5E5),
                  )
                  : const SizedBox(height: 2),
        ),
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.textLabel,
          ),
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}
