import 'package:flutter/material.dart';

/// 底部面板一律用這個（使用者要求 2026-12：每個畫面、彈窗都要有返回／關閉鍵）。
/// 頂端一列：中間拖曳把手、右上角 ✕ 關閉；其餘參數同 [showModalBottomSheet]。
Future<T?> showQmSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = true, // 保留參數相容；把手一律由這裡畫
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: true, // 全高面板不蓋到狀態列
      showDragHandle: false, // 主題預設會畫一條，這裡自己畫（把手＋✕），避免出現兩條（1.9.1）
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: double.infinity, // Stack 要撐滿寬度，✕ 才會在右上角（1.9.0 疊在把手上）
          height: 48,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            PositionedDirectional(
              end: 4,
              child: IconButton(
                icon: const Icon(Icons.close),
                tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
                onPressed: () => Navigator.of(ctx).maybePop(),
              ),
            ),
          ]),
        ),
        Flexible(child: Builder(builder: builder)),
      ]),
    );
