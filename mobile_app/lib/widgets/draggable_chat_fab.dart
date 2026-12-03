import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../services/chat_service.dart';
import 'realtime_chat_modal.dart';

class DraggableChatFab extends StatefulWidget {
  final String role;
  final String tooltip;
  final Widget child;

  const DraggableChatFab({
    super.key,
    required this.role,
    required this.tooltip,
    required this.child,
  });

  @override
  State<DraggableChatFab> createState() => _DraggableChatFabState();
}

class _DraggableChatFabState extends State<DraggableChatFab> {
  double? _left;
  double? _top;
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const fabSize = 56.0;
        const margin = 14.0;
        const bottomOffset = 76.0;

        final minLeft = margin;
        final maxLeft = (constraints.maxWidth - fabSize - margin).clamp(
          minLeft,
          double.infinity,
        );
        final minTop = margin;
        final maxTop = (constraints.maxHeight - fabSize - bottomOffset).clamp(
          minTop,
          double.infinity,
        );

        final currentLeft = (_left ?? maxLeft).clamp(minLeft, maxLeft);
        final currentTop = (_top ?? maxTop).clamp(minTop, maxTop);

        return Stack(
          children: [
            widget.child,
            AnimatedPositioned(
              duration: _isDragging
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              left: currentLeft,
              top: currentTop,
              child: GestureDetector(
                onPanStart: (_) => setState(() => _isDragging = true),
                onPanUpdate: (details) {
                  setState(() {
                    _left = (currentLeft + details.delta.dx).clamp(
                      minLeft,
                      maxLeft,
                    );
                    _top = (currentTop + details.delta.dy).clamp(
                      minTop,
                      maxTop,
                    );
                  });
                },
                onPanEnd: (_) {
                  final midX = (minLeft + maxLeft) / 2;
                  final midY = (minTop + maxTop) / 2;
                  setState(() {
                    _isDragging = false;
                    _left = currentLeft < midX ? minLeft : maxLeft;
                    _top = currentTop < midY ? minTop : maxTop;
                  });
                },
                child: ListenableBuilder(
                  listenable: ChatService.instance,
                  builder: (context, _) {
                    final auth = Provider.of<AuthProvider>(
                      context,
                      listen: false,
                    );
                    final userId = auth.currentUser?.id ?? '';
                    final unread = ChatService.instance.getUnreadCount(
                      userId,
                      widget.role,
                    );
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        FloatingActionButton(
                          heroTag: '${widget.role}_draggable_chat_fab',
                          tooltip: widget.tooltip,
                          backgroundColor: AppTheme.navyColor,
                          foregroundColor: Colors.white,
                          onPressed: () => RealtimeChatModal.show(context),
                          child: const Icon(Icons.chat_bubble_rounded),
                        ),
                        if (unread > 0)
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: const BoxDecoration(
                                color: Colors.redAccent,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 20,
                                minHeight: 20,
                              ),
                              child: Center(
                                child: Text(
                                  '$unread',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
