/// The web has no notifications, so there is nothing to link.
void prepareBackgroundIsolate() {}

void listenForReminders({
  required void Function(String action, String payload) onAction,
  required void Function() onDataChanged,
}) {}

void stopListeningForReminders() {}

Future<bool> sendActionToApp(String action, String payload) async => false;

void tellAppDataChanged() {}
