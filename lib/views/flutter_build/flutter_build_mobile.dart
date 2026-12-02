part of 'flutter_build_view.dart';

class _FlutterBuildMobile extends StatelessWidget {
  final FlutterBuildViewModel viewModel;

  const _FlutterBuildMobile(this.viewModel);

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('FlutterBuildMobile')),
    );
  }
}
