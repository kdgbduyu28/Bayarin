import 'dart:isolate';
import 'dart:ui';

/// Reminder buttons run in a separate isolate. When the app is running too,
/// this hands them to it, so only one of the two writes the data.
const _portName = 'bayarin.reminders';

ReceivePort? _port;

/// Makes plugins usable from the isolate the buttons run in.
void prepareBackgroundIsolate() => DartPluginRegistrant.ensureInitialized();

/// Called by the app: takes over button taps for as long as it runs.
void listenForReminders({
  required void Function(String action, String payload) onAction,
  required void Function() onDataChanged,
}) {
  stopListeningForReminders();
  final port = _port = ReceivePort();
  IsolateNameServer.registerPortWithName(port.sendPort, _portName);
  port.listen((message) {
    if (message case [final String action, final String payload, final SendPort reply]) {
      reply.send(true);
      onAction(action, payload);
    } else {
      onDataChanged();
    }
  });
}

void stopListeningForReminders() {
  _port?.close();
  _port = null;
  // Also clears a name left behind by an app isolate that was killed.
  IsolateNameServer.removePortNameMapping(_portName);
}

/// True once the running app has taken the tap. False when it is closed: the
/// name can outlive the app, so only an answer counts.
Future<bool> sendActionToApp(String action, String payload) async {
  final app = IsolateNameServer.lookupPortByName(_portName);
  if (app == null) return false;
  final reply = ReceivePort();
  app.send([action, payload, reply.sendPort]);
  final taken = await reply.first.timeout(const Duration(seconds: 2), onTimeout: () => false);
  reply.close();
  return taken == true;
}

/// Tells an app that did not take the tap to reread its data.
void tellAppDataChanged() => IsolateNameServer.lookupPortByName(_portName)?.send(null);
