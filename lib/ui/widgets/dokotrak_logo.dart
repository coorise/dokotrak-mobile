import 'package:material_ui/material_ui.dart';

/// Displays the official DokoTrak logo inside a crisp rounded container so it
/// stays high-contrast on both dark and light themes.
class DokoTrakLogo extends StatelessWidget {
  final double size;
  final double borderRadius;
  final double padding;

  const DokoTrakLogo({
    super.key,
    this.size = 36,
    this.borderRadius = 10,
    this.padding = 4,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Image.asset(
        'assets/images/logo.png',
        fit: BoxFit.contain,
      ),
    );
  }
}
