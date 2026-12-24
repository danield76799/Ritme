import 'package:flutter/widgets.dart';

/// Houdt [ChangeNotifier]-controllers (zoals [TextEditingController]) in leven
/// zolang [child] gemount is — bijvoorbeeld in een dialog of bottom sheet — en
/// ruimt ze op in [State.dispose] zodra de route-animatie volledig klaar is.
class OwnedControllers extends StatefulWidget {
  final List<ChangeNotifier> controllers;
  final Widget child;

  const OwnedControllers({
    super.key,
    required this.controllers,
    required this.child,
  });

  @override
  State<OwnedControllers> createState() => _OwnedControllersState();
}

class _OwnedControllersState extends State<OwnedControllers> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
