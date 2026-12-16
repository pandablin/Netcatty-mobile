import 'package:flutter/material.dart';

import '../../infrastructure/ai/ai_workspace.dart';
import '../localization/localized_widgets.dart';
import 'apple_controls.dart';

Future<bool> confirmAiRisk(BuildContext context, AiWorkspace workspace) async {
  if (await workspace.riskAcknowledged()) return true;
  if (!context.mounted) return false;
  final accepted = await showAppleDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AppleAlertDialog(
      title: const LText('使用 AI Agent 前请了解风险'),
      content: const SingleChildScrollView(
        child: LText(
          'AI 可能生成错误或危险命令，造成数据丢失、服务中断或安全问题。默认每条命令都需要确认；切换自动模式后，Agent 会通过当前 SSH 连接的独立后台通道执行命令，可能在你离开应用后继续处理。执行前请检查完整命令并做好备份。仅建议模式中的执行按钮会向当前终端发送命令，请先确认终端状态。\n\n'
          '对话和 Agent 执行命令的输出（stdout / stderr）会发送给你配置的 AI 服务商，即使“终端输出上传”已关闭。该开关只控制是否附带当前交互终端的近期内容。脱敏无法保证移除所有敏感信息，请勿上传密码、密钥或隐私数据。',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const LText('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const LText('了解了'),
        ),
      ],
    ),
  );
  if (accepted != true) return false;
  await workspace.acknowledgeRisk();
  return true;
}

/// Resizing uses the header, leaving reverse chat scrolling independent.
class ResizableAiPanel extends StatefulWidget {
  const ResizableAiPanel({super.key, required this.builder});
  final Widget Function(GestureDragUpdateCallback onResize) builder;
  @override
  State<ResizableAiPanel> createState() => _ResizableAiPanelState();
}

class _ResizableAiPanelState extends State<ResizableAiPanel> {
  double _extent = .9;
  @override
  Widget build(BuildContext context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              key: const ValueKey('ai-resizable-panel'),
              height: constraints.maxHeight *
                  (MediaQuery.viewInsetsOf(context).bottom > 0 ? 1 : _extent),
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(_extent >= 1 ? 0 : 24),
                ),
                child: widget.builder((details) {
                  if (constraints.maxHeight <= 0) return;
                  setState(
                    () => _extent =
                        (_extent - details.delta.dy / constraints.maxHeight)
                            .clamp(
                      .55,
                      1,
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      );
}
