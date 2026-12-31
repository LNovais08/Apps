import 'package:app_flutter/screens/login_screen.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:material_ui/material_ui.dart';

/// Volta ao login, por padrão avisando que a sessão foi recusada.
void returnToLogin(BuildContext context, {String? message}) {
  final messenger = ScaffoldMessenger.of(context);
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (_) => false,
  );
  messenger.showSnackBar(
    SnackBar(content: Text(message ?? const SessionExpiredException().message)),
  );
}

/// Mantém o formulário aberto, com os dados digitados, se o envio falhar.
mixin FormSubmission<T extends StatefulWidget> on State<T> {
  bool isSaving = false;
  String? saveError;

  /// Fecha a tela devolvendo o que [save] retornar.
  Future<void> submit(Future<Object?> Function() save) async {
    if (isSaving) return;
    setState(() {
      isSaving = true;
      saveError = null;
    });
    try {
      final result = await save();
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop(result);
      }
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        isSaving = false;
        saveError = error.message;
      });
    }
  }

  Widget buildSaveError(BuildContext context) => saveError == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            saveError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        );
}

const savingIndicator = SizedBox.square(
  dimension: 18,
  child: CircularProgressIndicator(strokeWidth: 2),
);
