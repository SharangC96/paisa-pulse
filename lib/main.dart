import 'package:material_ui/material_ui.dart';

import 'state/app_controller.dart';
import 'ui/screens/home_shell.dart';
import 'ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PaisaPulseApp());
}

class PaisaPulseApp extends StatefulWidget {
  const PaisaPulseApp({super.key, this.controller});

  final AppController? controller;

  @override
  State<PaisaPulseApp> createState() => _PaisaPulseAppState();
}

class _PaisaPulseAppState extends State<PaisaPulseApp> {
  late final AppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _controller.initialize();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Paisa Pulse',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: AppTheme.resolveThemeMode(_controller.themeModeKey),
          home: HomeShell(controller: _controller),
        );
      },
    );
  }
}
