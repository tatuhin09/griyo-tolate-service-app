import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/services/message_policy.dart';

void main() {
  test('conversation id is stable regardless of participant order', () {
    final first = MessagePolicy.conversationDocumentId(
      firstUserId: 'user-b',
      secondUserId: 'user-a',
      postId: 'post-42',
      type: 'property',
    );
    final second = MessagePolicy.conversationDocumentId(
      firstUserId: 'user-a',
      secondUserId: 'user-b',
      postId: 'post-42',
      type: 'property',
    );

    expect(first, second);
    expect(first, startsWith('c_'));
  });

  test('different conversation context gets a different id', () {
    final property = MessagePolicy.conversationDocumentId(
      firstUserId: 'user-a',
      secondUserId: 'user-b',
      postId: 'post-42',
      type: 'property',
    );
    final service = MessagePolicy.conversationDocumentId(
      firstUserId: 'user-a',
      secondUserId: 'user-b',
      postId: 'post-42',
      type: 'service_request',
    );

    expect(property, isNot(service));
  });

  test('hidden and counterpart helpers use participant scoped data', () {
    final data = <String, dynamic>{
      'participants': ['me', 'other'],
      'hiddenFor': {'me': true},
    };

    expect(MessagePolicy.isParticipant(data, 'me'), isTrue);
    expect(MessagePolicy.isHiddenFor(data, 'me'), isTrue);
    expect(MessagePolicy.isHiddenFor(data, 'other'), isFalse);
    expect(MessagePolicy.counterpartId(data, 'me'), 'other');
    expect(MessagePolicy.counterpartId(data, 'outsider'), isNull);
  });

  test('message text is trimmed and bounded', () {
    expect(MessagePolicy.cleanMessageText('  hello  '), 'hello');
    expect(MessagePolicy.cleanMessageText('   '), isEmpty);
    expect(
      () => MessagePolicy.cleanMessageText(List.filled(2001, 'x').join()),
      throwsArgumentError,
    );
  });
}
