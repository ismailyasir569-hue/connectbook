import 'package:material_ui/material_ui.dart';
import 'application_view_model.dart';

part 'application_mobile.dart';
part 'application_tablet.dart';
part 'application_desktop.dart';

class ApplicationView extends StatelessWidget {
  const ApplicationView({super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = ApplicationViewModel();

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) {
          return _ApplicationDesktop(viewModel);
        }
        if (constraints.maxWidth >= 700) {
          return _ApplicationTablet(viewModel);
        }
        return _ApplicationMobile(viewModel);
      },
    );
  }
}
