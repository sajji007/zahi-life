import 'package:material_ui/material_ui.dart';

import '../core/branding.dart';

/// Temporary "ZL" mark. Replace by swapping this widget and the launcher icon;
/// no screen draws the logo any other way.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: Brand.productName,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.28),
            gradient: const LinearGradient(colors: [Brand.deepBlue, Brand.royalBlue], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Text(Brand.shortMark,
              style: TextStyle(color: Brand.white, fontWeight: FontWeight.w800, fontSize: size * 0.4, letterSpacing: 1)),
        ),
      );
}
