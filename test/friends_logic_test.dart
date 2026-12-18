import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/friends_logic.dart';

void main() {
  test('request id is directional and stable', () {
    expect(friendRequestId('a', 'b'), 'a_b');
    expect(friendRequestId('b', 'a'), isNot(friendRequestId('a', 'b')));
  });

  test('cannot send a request to yourself', () {
    expect(
      friendRequestBlocker(
        me: 'a', target: 'a', alreadyFriends: false,
        requestAlreadySent: false, requestAlreadyReceived: false, blockedByTarget: false,
      ),
      'self',
    );
  });

  test('no duplicate requests in either direction', () {
    expect(
      friendRequestBlocker(
        me: 'a', target: 'b', alreadyFriends: false,
        requestAlreadySent: true, requestAlreadyReceived: false, blockedByTarget: false,
      ),
      'sent',
    );
    expect(
      friendRequestBlocker(
        me: 'a', target: 'b', alreadyFriends: false,
        requestAlreadySent: false, requestAlreadyReceived: true, blockedByTarget: false,
      ),
      'received',
    );
  });

  test('a blocked target receives nothing', () {
    expect(
      friendRequestBlocker(
        me: 'a', target: 'b', alreadyFriends: false,
        requestAlreadySent: false, requestAlreadyReceived: false, blockedByTarget: true,
      ),
      'blocked',
    );
  });

  test('a fresh valid request is allowed', () {
    expect(
      friendRequestBlocker(
        me: 'a', target: 'b', alreadyFriends: false,
        requestAlreadySent: false, requestAlreadyReceived: false, blockedByTarget: false,
      ),
      isNull,
    );
  });

  test('username pattern', () {
    expect(usernamePattern.hasMatch('ab'), isFalse);
    expect(usernamePattern.hasMatch('kak_zen1'), isTrue);
    expect(usernamePattern.hasMatch('Bad Name'), isFalse);
  });
}
