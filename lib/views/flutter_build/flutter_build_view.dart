import 'package:material_ui/material_ui.dart';
import 'flutter_build_view_model.dart';

part 'flutter_build_mobile.dart';
part 'flutter_build_tablet.dart';
part 'flutter_build_desktop.dart';

class FlutterBuildView extends StatelessWidget {
  const FlutterBuildView({super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = FlutterBuildViewModel();

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) {
          return _FlutterBuildDesktop(viewModel);
        }
        if (constraints.maxWidth >= 700) {
          return _FlutterBuildTablet(viewModel);
        }
        return _FlutterBuildMobile(viewModel);
      },
    );
  }
}
