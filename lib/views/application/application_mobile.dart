part of 'application_view.dart';

class _ApplicationMobile extends StatelessWidget {
  final ApplicationViewModel viewModel;

  const _ApplicationMobile(this.viewModel);

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('ApplicationMobile')),
    );
  }
}
