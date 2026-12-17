import 'package:flutter/material.dart';

import '../localization/localized_widgets.dart';
import 'apple_controls.dart';

Future<String?> promptKeyPassphraseDialog(BuildContext context) {
  var passphrase = '';
  var obscure = true;
  return showAppleDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AppleAlertDialog(
        icon: const Icon(Icons.key_outlined),
        title: const LText('输入私钥口令'),
        content: TextField(
          obscureText: obscure,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (text) => passphrase = text,
          onSubmitted: (text) => Navigator.pop(context, text),
          decoration: LInputDecoration(
            labelText: '口令',
            suffixIcon: IconButton(
              icon: Icon(
                  obscure ? Icons.visibility_outlined : Icons.visibility_off),
              onPressed: () => setDialogState(() => obscure = !obscure),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LText('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, passphrase),
            child: const LText('解锁'),
          ),
        ],
      ),
    ),
  );
}
