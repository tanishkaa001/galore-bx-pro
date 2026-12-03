class NordicDisconnectEvent {
  const NordicDisconnectEvent({required this.type, required this.message});

  final int type;
  final String message;

  static const generic = NordicDisconnectEvent(type: 0, message: 'Device disconnected');

  static NordicDisconnectEvent? fromNotificationBytes(List<int> value) {
    if (value.isEmpty) {
      return null;
    }
    final type = value[0] & 0xFF;
    switch (type) {
      case 1:
        return const NordicDisconnectEvent(
          type: 1,
          message: 'Password changed, please reconnect',
        );
      case 2:
        return const NordicDisconnectEvent(
          type: 2,
          message: 'Factory reset, please reconnect',
        );
      default:
        return generic;
    }
  }
}

class NordicLockTimeoutEvent {
  const NordicLockTimeoutEvent();
}
