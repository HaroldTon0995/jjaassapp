import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mobile_app/core/routes/app_routes.dart';
import 'package:mobile_app/models/chat_message_model.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/order_provider.dart';
import 'package:mobile_app/screens/splash/splash_screen.dart';
import 'package:mobile_app/services/ai_support_service.dart';
import 'package:mobile_app/services/chat_service.dart';
import 'package:mobile_app/widgets/draggable_chat_fab.dart';

void main() {
  group('ChatMessageModel & ChatService core flows', () {
    setUp(() {
      ChatService.instance.resetForTest();
    });

    test('ChatMessageModel serializes and copies sendStatus cleanly', () {
      final now = DateTime(2026, 12, 4, 12, 0);
      final msg = ChatMessageModel(
        id: 'm1',
        conversationId: 'support_cust1',
        senderId: 'cust1',
        senderName: 'Juan',
        senderRole: 'customer',
        receiverId: 'admin',
        receiverName: 'Station Admin',
        receiverRole: 'admin',
        message: 'Magkano po ang refill?',
        createdAt: now,
        sendStatus: ChatSendStatus.failed,
      );

      final json = msg.toJson();
      expect(json['id'], 'm1');
      expect(json['conversation_id'], 'support_cust1');
      expect(json.containsKey('sendStatus'), isFalse);

      final parsed = ChatMessageModel.fromJson(json);
      expect(parsed.message, 'Magkano po ang refill?');
      expect(parsed.sendStatus, ChatSendStatus.sent);

      final retried = msg.copyWith(sendStatus: ChatSendStatus.sending);
      expect(retried.sendStatus, ChatSendStatus.sending);
      expect(retried.message, msg.message);
    });

    test('ChatService tracks unread counts, read receipts, retry, and deletion',
        () async {
      final service = ChatService.instance;
      service.setTestMode(localOnly: true);
      final t1 = DateTime(2026, 12, 4, 10, 0);
      final t2 = DateTime(2026, 12, 4, 10, 5);

      service.addTestMessage(
        ChatMessageModel(
          id: 'm1',
          conversationId: 'support_c1',
          senderId: 'admin',
          senderName: 'Station Admin',
          senderRole: 'admin',
          receiverId: 'c1',
          receiverRole: 'customer',
          message: 'Papunta na po ang driver.',
          createdAt: t1,
        ),
      );
      service.addTestMessage(
        ChatMessageModel(
          id: 'm2',
          conversationId: 'support_c1',
          senderId: 'c1',
          senderName: 'Ana',
          senderRole: 'customer',
          receiverId: 'admin',
          receiverRole: 'admin',
          message: 'Salamat po!',
          createdAt: t2,
        ),
      );

      expect(service.getConversationMessages('support_c1').length, 2);
      expect(service.getUnreadCount('c1', 'customer'), 1);

      service.markConversationAsRead('support_c1', 'customer');
      expect(service.getUnreadCount('c1', 'customer'), 0);

      // Simulate failed send and tap-to-retry
      service.setTestMode(localOnly: true, forceFailSend: true);
      final sentOk = await service.sendMessage(
        conversationId: 'support_c1',
        senderId: 'c1',
        senderName: 'Ana',
        senderRole: 'customer',
        receiverId: 'admin',
        receiverRole: 'admin',
        text: 'Offline message',
      );
      expect(sentOk, isFalse);
      final failedMsg = service.getConversationMessages('support_c1').last;
      expect(failedMsg.sendStatus, ChatSendStatus.failed);

      service.setTestMode(localOnly: true, forceFailSend: false);
      final retriedOk = await service.retryMessage(failedMsg.id);
      expect(retriedOk, isTrue);

      final deletedOne = await service.deleteMessagesByIds(['m1']);
      expect(deletedOne, isTrue);
      expect(service.getConversationMessages('support_c1').length, 2);

      final deletedAll = await service.deleteConversationMessages('support_c1');
      expect(deletedAll, isTrue);
      expect(service.getConversationMessages('support_c1'), isEmpty);
    });
  });

  group('AiSupportService Filipino & route optimization', () {
    test('Responds in formal Filipino when driver requests route optimization',
        () async {
      final orderProvider = OrderProvider();
      final reply = await AiSupportService.getChatResponseWithEscalation(
        query: 'Pakiayos po ang ruta ng paghahatid',
        isDriver: true,
        isAdmin: false,
        userId: 'driver_1',
        userName: 'Tonton',
        orderProvider: orderProvider,
      );

      expect(reply.isFilipino, isTrue);
      expect(reply.shouldEscalateToAdmin, isFalse);
      expect(reply.text, contains('Abiso sa Pag-aayos ng Ruta'));
    });

    test('Responds in English when driver requests English route optimization',
        () async {
      final orderProvider = OrderProvider();
      final reply = await AiSupportService.getChatResponseWithEscalation(
        query: 'optimize route',
        isDriver: true,
        isAdmin: false,
        userId: 'driver_1',
        userName: 'Tonton',
        orderProvider: orderProvider,
      );

      expect(reply.isFilipino, isFalse);
      expect(reply.shouldEscalateToAdmin, isFalse);
      expect(reply.text, contains('Route Optimization Notice'));
    });
  });

  group('AppRoutes fallback & DraggableChatFab widget', () {
    testWidgets('Unknown route "sb" falls back to SplashScreen cleanly',
        (tester) async {
      final route =
          AppRoutes.generateRoute(const RouteSettings(name: 'sb')) as MaterialPageRoute;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ],
          child: MaterialApp(
            onGenerateRoute: AppRoutes.generateRoute,
            home: Builder(builder: (ctx) => route.builder(ctx)),
          ),
        ),
      );
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('DraggableChatFab renders and snaps smoothly after drag',
        (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DraggableChatFab(
                role: 'customer',
                tooltip: 'Chat',
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      final fabFinder = find.byType(FloatingActionButton);
      expect(fabFinder, findsOneWidget);

      final initialCenter = tester.getCenter(fabFinder);
      await tester.timedDrag(
        fabFinder,
        const Offset(-550, -150),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();

      final snappedCenter = tester.getCenter(fabFinder);
      // Should have snapped to the left edge after dragging past center
      expect(snappedCenter.dx, lessThan(initialCenter.dx));
    });
  });
}
