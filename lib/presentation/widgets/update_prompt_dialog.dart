import 'package:flutter/material.dart';

import '../../infrastructure/update_check_service.dart';
import '../localization/localized_widgets.dart';
import 'apple_controls.dart';

enum UpdatePromptAction { update, skipVersion, later }

Future<UpdatePromptAction?> showAppleUpdatePromptDialog({
  required BuildContext context,
  required UpdateCheckResult result,
}) =>
    showAppleDialog<UpdatePromptAction>(
      context: context,
      builder: (_) => AppleUpdatePromptDialog(result: result),
    );

class AppleUpdatePromptDialog extends StatelessWidget {
  const AppleUpdatePromptDialog({
    super.key,
    required this.result,
  });

  final UpdateCheckResult result;

  @override
  Widget build(BuildContext context) {
    return AppleAlertDialog(
      icon: const Icon(Icons.system_update_alt),
      title: LText('发现新版本 v${result.latestVersion}'),
      content: LText(
        '当前版本 v${result.currentVersion}，GitHub 已发布新版本 v${result.latestVersion}',
      ),
      // In stacked AppleAlertDialog layout (`_RenderAppleAlertActions`),
      // actions[1] sits on top, actions[2] in the middle, and actions[0] at the bottom.
      dialogActions: [
        AppleDialogAction(
          key: const ValueKey('update-dialog-later'),
          label: '下次再说',
          onPressed: () => Navigator.of(context).pop(UpdatePromptAction.later),
        ),
        AppleDialogAction(
          key: const ValueKey('update-dialog-update'),
          label: '查看下载页',
          isDefault: true,
          onPressed: () => Navigator.of(context).pop(UpdatePromptAction.update),
        ),
        AppleDialogAction(
          key: const ValueKey('update-dialog-skip'),
          label: '跳过此版本',
          onPressed: () =>
              Navigator.of(context).pop(UpdatePromptAction.skipVersion),
        ),
      ],
    );
  }
}
