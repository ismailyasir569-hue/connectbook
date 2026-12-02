part of 'application_view.dart';

class _ApplicationDesktop extends StatelessWidget {
  final ApplicationViewModel viewModel;

  const _ApplicationDesktop(this.viewModel);

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('ApplicationDesktop')),
    );
  }
}
