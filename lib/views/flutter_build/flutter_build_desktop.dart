part of 'flutter_build_view.dart';

class _FlutterBuildDesktop extends StatelessWidget {
  final FlutterBuildViewModel viewModel;

  const _FlutterBuildDesktop(this.viewModel);

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('FlutterBuildDesktop')),
    );
  }
}
