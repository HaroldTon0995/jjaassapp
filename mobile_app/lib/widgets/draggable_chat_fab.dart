import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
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
  static final Map<String, ({bool onRight, double yRatio})> _savedPositions = {};

  double? _left;
  double? _top;
  bool _onRight = true;
  double _yRatio = 1.0;
  bool _hasCustomPos = false;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    final cached = _savedPositions[widget.role];
    if (cached != null) {
      _onRight = cached.onRight;
      _yRatio = cached.yRatio;
      _hasCustomPos = true;
    } else {
      _loadPersistedPosition();
    }
  }

  Future<void> _loadPersistedPosition() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/chat_head_${widget.role}.json');
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString());
        if (data is Map && mounted && !_isDragging) {
          final onRight = data['onRight'] == true;
          final yRatio = (data['yRatio'] as num?)?.toDouble() ?? 1.0;
          setState(() {
            _onRight = onRight;
            _yRatio = yRatio.clamp(0.0, 1.0);
            _hasCustomPos = true;
            _left = null;
            _top = null;
            _savedPositions[widget.role] = (
              onRight: _onRight,
              yRatio: _yRatio,
            );
          });
        }
      }
    } catch (_) {
      // Ignore storage errors and fall back to default corner.
    }
  }

  Future<void> _savePersistedPosition(bool onRight, double yRatio) async {
    _savedPositions[widget.role] = (onRight: onRight, yRatio: yRatio);
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/chat_head_${widget.role}.json');
      await file.writeAsString(
        jsonEncode({'onRight': onRight, 'yRatio': yRatio}),
      );
    } catch (_) {
      // Ignore storage errors.
    }
  }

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

        final defaultLeft = _hasCustomPos
            ? (_onRight ? maxLeft : minLeft)
            : maxLeft;
        final defaultTop = _hasCustomPos
            ? (minTop + (maxTop - minTop) * _yRatio)
            : maxTop;

        final currentLeft = (_left ?? defaultLeft).clamp(minLeft, maxLeft);
        final currentTop = (_top ?? defaultTop).clamp(minTop, maxTop);

        return Stack(
          children: [
            widget.child,
            AnimatedPositioned(
              duration: _isDragging
                  ? Duration.zero
                  : const Duration(milliseconds: 360),
              curve: Curves.easeOutBack,
              left: currentLeft,
              top: currentTop,
              child: AnimatedScale(
                scale: _isDragging ? 1.10 : 1.0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                child: GestureDetector(
                  onPanStart: (_) => setState(() {
                    _isDragging = true;
                    _left = currentLeft;
                    _top = currentTop;
                  }),
                  onPanUpdate: (details) {
                    setState(() {
                      _left = ((_left ?? currentLeft) + details.delta.dx).clamp(
                        minLeft,
                        maxLeft,
                      );
                      _top = ((_top ?? currentTop) + details.delta.dy).clamp(
                        minTop,
                        maxTop,
                      );
                    });
                  },
                  onPanEnd: (details) {
                    final vx = details.velocity.pixelsPerSecond.dx;
                    final vy = details.velocity.pixelsPerSecond.dy;
                    final midX = (minLeft + maxLeft) / 2;

                    final projectedX = currentLeft + (vx * 0.12);
                    final snapRight = projectedX >= midX;
                    final snappedLeft = snapRight ? maxLeft : minLeft;
                    final snappedTop = (currentTop + (vy * 0.10)).clamp(
                      minTop,
                      maxTop,
                    );
                    final spanY = (maxTop - minTop);
                    final ratioY = spanY > 0
                        ? ((snappedTop - minTop) / spanY).clamp(0.0, 1.0)
                        : 1.0;

                    setState(() {
                      _isDragging = false;
                      _onRight = snapRight;
                      _yRatio = ratioY;
                      _hasCustomPos = true;
                      _left = snappedLeft;
                      _top = snappedTop;
                    });
                    _savePersistedPosition(snapRight, ratioY);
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
                            elevation: _isDragging ? 10 : 6,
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
            ),
          ],
        );
      },
    );
  }
}
