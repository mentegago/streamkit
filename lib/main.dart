import 'package:flutter/widgets.dart';

import 'app/reader_runtime.dart';
import 'app/streamkit_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runReader(await ReaderRuntime.load());
}
