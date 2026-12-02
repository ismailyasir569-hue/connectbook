part of 'flutter_build_view.dart';

class _FlutterBuildTablet extends StatelessWidget {
  final FlutterBuildViewModel viewModel;

  const _FlutterBuildTablet(this.viewModel);

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('FlutterBuildTablet')),
    );
  }
}
