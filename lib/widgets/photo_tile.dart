import 'package:flutter/material.dart';

import 'package:cosmetix/core/theme/app_colors.dart';

/// The app's generic photo of a category (assets/photos, licences in
/// CREDITS.txt): not a photo of a catalog product. Null: no photo, the
/// category is shown without one.
String? categoryPhoto(String? category) => switch (category) {
  'Макияж' => 'assets/photos/palette.jpg',
  'Уход за лицом' => 'assets/photos/bottle.jpg',
  'Парфюмерия' => 'assets/photos/perfume.jpg',
  'Тело и ванна' => 'assets/photos/cream.jpg',
  _ => null,
};

/// A photo with rounded corners and a name on a plain white label (flat: no
/// shadow, no gradient over the photo). A tile of the home screen and the
/// banner of a category page.
class PhotoTile extends StatelessWidget {
  const PhotoTile({
    super.key,
    required this.photo,
    required this.label,
    this.onTap,
    this.height,
  });

  final String photo;
  final String label;
  final VoidCallback? onTap;

  /// Fixed height (a banner); a tile takes the size of its grid cell.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final tile = Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.pal.pinkSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            photo,
            fit: BoxFit.cover,
            cacheWidth: 700,
            errorBuilder: (_, _, _) => const SizedBox(),
          ),
          Positioned(
            left: 10,
            bottom: 10,
            right: 10,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                // white in both themes: dark text
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E1A1C),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return tile;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: tile,
    );
  }
}
