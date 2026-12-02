part of 'application_view.dart';

class _ApplicationTablet extends StatelessWidget {
  final ApplicationViewModel viewModel;

  const _ApplicationTablet(this.viewModel);

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('ApplicationTablet')),
    );
  }
}
