import 'package:flutter_test/flutter_test.dart';
import 'package:admin_panel/models/chat_message_model.dart';
import 'package:admin_panel/services/chat_service.dart';

void main() {
  group('Admin ChatMessageModel & ChatService reliability', () {
    setUp(() {
      ChatService.instance.resetForTest();
    });

    test('ChatMessageModel serializes and preserves sendStatus copyWith', () {
      final now = DateTime(2026, 12, 4, 19, 30);
      final msg = ChatMessageModel(
        id: 'adm_1',
        conversationId: 'support_cust1',
        senderId: 'admin',
        senderName: 'Station Admin',
        senderRole: 'admin',
        receiverId: 'cust1',
        receiverRole: 'customer',
        message: 'Papunta na po ang delivery.',
        createdAt: now,
        sendStatus: ChatSendStatus.failed,
      );

      final json = msg.toJson();
      expect(json['id'], 'adm_1');
      expect(json.containsKey('sendStatus'), isFalse);

      final parsed = ChatMessageModel.fromJson(json);
      expect(parsed.sendStatus, ChatSendStatus.sent);

      final retrying = msg.copyWith(sendStatus: ChatSendStatus.sending);
      expect(retrying.sendStatus, ChatSendStatus.sending);
    });

    test('ChatService tracks retry, syncError flag, unread, read, and delete',
        () async {
      final service = ChatService.instance;
      service.setTestMode(localOnly: true, hasSyncError: true);
      expect(service.hasSyncError, isTrue);

      service.setTestMode(localOnly: true, hasSyncError: false);
      expect(service.hasSyncError, isFalse);

      service.addTestMessage(
        ChatMessageModel(
          id: 'm1',
          conversationId: 'support_c1',
          senderId: 'c1',
          senderName: 'Ana',
          senderRole: 'customer',
          receiverId: 'admin',
          receiverRole: 'admin',
          message: 'Magkano po ang refill?',
          createdAt: DateTime(2026, 12, 4, 19, 0),
        ),
      );
      expect(service.getUnreadCount('admin', 'admin'), 1);

      service.markConversationAsRead('support_c1', 'admin');
      expect(service.getUnreadCount('admin', 'admin'), 0);

      service.setTestMode(localOnly: true, forceFailSend: true);
      final ok = await service.sendMessage(
        conversationId: 'support_c1',
        senderId: 'admin',
        senderName: 'Station Admin',
        senderRole: 'admin',
        receiverId: 'c1',
        receiverRole: 'customer',
        text: '₱30 po per slim gallon refill.',
      );
      expect(ok, isFalse);
      final failedMsg = service.getConversationMessages('support_c1').last;
      expect(failedMsg.sendStatus, ChatSendStatus.failed);

      service.setTestMode(localOnly: true, forceFailSend: false);
      final retried = await service.retryMessage(failedMsg.id);
      expect(retried, isTrue);

      expect(await service.deleteMessagesByIds(['m1']), isTrue);
      expect(service.getConversationMessages('support_c1').length, 1);

      expect(await service.deleteConversationMessages('support_c1'), isTrue);
      expect(service.getConversationMessages('support_c1'), isEmpty);
    });
  });
}
