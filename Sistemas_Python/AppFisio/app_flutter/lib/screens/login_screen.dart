import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/widgets/custom_button.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';
import 'package:app_flutter/screens/home_screen.dart';
import 'package:app_flutter/screens/forgot_password_screen.dart';
import 'package:app_flutter/screens/register_screen.dart';
import 'package:app_flutter/services/google_sign_in_button.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/utils/validators.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  // O plugin só pode ser inicializado uma vez, e o login é recriado ao sair.
  static bool _googleSignInInitialized = false;
  bool _googleWebReady = false;
  String? _googleWebError;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleAuthSubscription;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) unawaited(_initializeGoogleSignInForWeb());
  }

  @override
  void dispose() {
    _googleAuthSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleSignInInitialized) return;
    await GoogleSignIn.instance.initialize(
      clientId: kIsWeb ? _googleWebClientId : null,
      serverClientId: kIsWeb ? null : _googleWebClientId,
    );
    _googleSignInInitialized = true;
  }

  Future<void> _initializeGoogleSignInForWeb() async {
    if (_googleWebClientId.isEmpty) {
      if (mounted) {
        setState(() {
          _googleWebError =
              'Configure GOOGLE_WEB_CLIENT_ID para habilitar o login Google.';
        });
      }
      return;
    }

    try {
      await _ensureGoogleSignInInitialized();
      _googleAuthSubscription = GoogleSignIn.instance.authenticationEvents
          .listen(
            _handleGoogleAuthenticationEvent,
            onError: _handleGoogleAuthenticationError,
          );
      if (mounted) setState(() => _googleWebReady = true);
    } on GoogleSignInException catch (error) {
      if (mounted) {
        setState(() => _googleWebError = _googleSignInErrorMessage(error));
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _googleWebError =
              error.message ?? 'Não foi possível iniciar o login Google.',
        );
      }
    }
  }

  void _handleGoogleAuthenticationEvent(GoogleSignInAuthenticationEvent event) {
    if (event is GoogleSignInAuthenticationEventSignIn) {
      unawaited(_runGoogleLogin(() async => event.user.authentication.idToken));
    }
  }

  void _handleGoogleAuthenticationError(Object error, StackTrace stackTrace) {
    if (!mounted) return;
    if (error is GoogleSignInException &&
        error.code == GoogleSignInExceptionCode.canceled) {
      return;
    }
    final message = error is GoogleSignInException
        ? _googleSignInErrorMessage(error)
        : 'Não foi possível concluir o login Google: $error';
    setState(() => _googleWebError = message);
  }

  String _googleSignInErrorMessage(GoogleSignInException error) {
    if (error.code == GoogleSignInExceptionCode.canceled) {
      return 'Login Google cancelado.';
    }
    return error.description?.trim().isNotEmpty == true
        ? error.description!
        : 'Falha ao autenticar com Google.';
  }

  Future<void> _handleGoogleLogin() {
    if (_googleWebClientId.isEmpty) {
      _showAuthenticationMessage(
        'Configure GOOGLE_WEB_CLIENT_ID para habilitar o login Google.',
      );
      return Future<void>.value();
    }

    return _runGoogleLogin(() async {
      await _ensureGoogleSignInInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken;
    });
  }

  Future<void> _runGoogleLogin(Future<String?> Function() getIdToken) async {
    if (_isLoading || !mounted) return;
    setState(() => _isLoading = true);

    try {
      final idToken = await getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw const ApiException(
          'O Google não retornou um token de autenticação.',
        );
      }
      await _completeGoogleLogin(idToken);
    } on GoogleSignInException catch (error) {
      if (error.code != GoogleSignInExceptionCode.canceled && mounted) {
        _showAuthenticationMessage(_googleSignInErrorMessage(error));
      }
    } on PlatformException catch (error) {
      if (mounted) {
        _showAuthenticationMessage(
          error.message ?? 'Não foi possível iniciar o login Google.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) _showAuthenticationMessage(error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _completeGoogleLogin(String idToken) async {
    var response = await ApiClient.instance.loginWithGoogle(idToken: idToken);
    if (response['requires_crefito'] == true) {
      final crefito = await _requestGoogleCrefito();
      if (!mounted || crefito == null) return;
      response = await ApiClient.instance.loginWithGoogle(
        idToken: idToken,
        crefito: crefito,
      );
    }

    if (response['user'] is! Map<String, dynamic>) {
      throw const ApiException(
        'A API retornou dados de login Google inválidos.',
      );
    }
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
  }

  Future<String?> _requestGoogleCrefito() {
    final formKey = GlobalKey<FormState>();
    var crefito = '';

    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Complete seu cadastro'),
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'CREFITO',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.characters,
            onChanged: (value) => crefito = value,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Informe seu CREFITO para continuar'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              Navigator.of(dialogContext).pop(crefito.trim());
            },
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  void _showAuthenticationMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await ApiClient.instance.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildGoogleSignInButton() {
    if (kIsWeb) {
      if (_isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_googleWebError != null) {
        return Column(
          children: [
            CustomButton(
              text: 'Google indisponível',
              onPressed: null,
              isOutlined: true,
              width: double.infinity,
            ),
            const SizedBox(height: 8),
            Text(
              _googleWebError!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      }
      if (!_googleWebReady) {
        return const Center(child: CircularProgressIndicator());
      }
      return SizedBox(height: 44, child: buildGoogleSignInButton());
    }

    return CustomButton(
      text: 'Continuar com Google',
      onPressed: _handleGoogleLogin,
      isLoading: _isLoading,
      isOutlined: true,
      prefixIcon: const Icon(Icons.g_mobiledata),
      width: double.infinity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo
                  Image.asset(
                    'assets/images/logo.png',
                    height: 180,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 12),

                  // Nome da marca
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'FisioVida',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: primaryColor,
                        letterSpacing: -1.0,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Tagline da marca
                  Text(
                    'Saúde • Movimento • Bem-estar',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: primaryColor.withValues(alpha: 0.7),
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Saudação
                  Text(
                    'Olá, seja bem-vinda!',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Subtítulo
                  Text(
                    'Acesse sua conta para continuar',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Campo Email
                  CustomTextField(
                    controller: _emailController,
                    label: '',
                    hintText: 'seu@email.com',
                    keyboardType: TextInputType.emailAddress,
                    prefixIcon: const Icon(Icons.email_outlined),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Informe seu e-mail';
                      }
                      if (!isValidEmail(value)) {
                        return 'E-mail inválido';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Campo Senha
                  CustomTextField(
                    controller: _passwordController,
                    label: '',
                    hintText: '••••••••',
                    obscureText: _obscurePassword,
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Informe sua senha';
                      }
                      if (value.length < 6) {
                        return 'Senha deve ter no mínimo 6 caracteres';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),

                  // Esqueci a senha
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ForgotPasswordScreen(),
                          ),
                        );
                      },
                      child: Text(
                        'Esqueci minha senha?',
                        style: TextStyle(
                          color: primaryColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Botão Entrar
                  CustomButton(
                    text: 'Entrar',
                    onPressed: _handleLogin,
                    isLoading: _isLoading,
                    width: double.infinity,
                  ),
                  const SizedBox(height: 32),

                  // Divisor
                  Row(
                    children: [
                      Expanded(child: Divider(color: theme.dividerColor)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'OU',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: theme.dividerColor)),
                    ],
                  ),
                  const SizedBox(height: 24),

                  _buildGoogleSignInButton(),
                  const SizedBox(height: 16),

                  // Tagline
                  Text(
                    'Cuidando de você em cada movimento 💜',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Cadastro
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Não tem conta? ',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: Text(
                          'Cadastre-se',
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
