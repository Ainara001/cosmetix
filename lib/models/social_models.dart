import 'package:cosmetix/core/beauty/beauty_codes.dart';
import 'package:cosmetix/core/utils/app_paths.dart';

class Review {
  const Review({
    required this.id,
    required this.productId,
    required this.userId,
    required this.author,
    required this.rating,
    required this.body,
    required this.createdAt,
    this.photoPath,
    this.isDemo = false,
    this.skinType,
    this.undertone,
  });

  final int id;
  final int productId;
  final int? userId;
  final String author;
  final int rating;
  final String body;
  final DateTime createdAt;

  /// Photo of the product attached by the author (local file), if any.
  final String? photoPath;

  /// A bundled example of the app, not a review of a real buyer: labelled as
  /// such and left out of the average rating.
  final bool isDemo;

  /// The author's skin type and undertone when the review was written (from
  /// the beauty profile); null when not known.
  final SkinType? skinType;
  final Undertone? undertone;

  factory Review.fromMap(Map<String, Object?> m) => Review(
    id: m['id'] as int,
    productId: m['product_id'] as int,
    userId: m['user_id'] as int?,
    author: m['author'] as String,
    rating: m['rating'] as int,
    body: m['body'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
    photoPath: AppPaths.resolve(m['photo_path'] as String?),
    isDemo: m['origin'] == 'demo',
    skinType: SkinType.fromCode(m['skin_type'] as String?),
    undertone: Undertone.fromCode(m['undertone'] as String?),
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.createdAt,
  });

  final int id;
  final bool isUser;
  final String text;
  final DateTime createdAt;

  factory ChatMessage.fromMap(Map<String, Object?> m) => ChatMessage(
    id: m['id'] as int,
    isUser: (m['is_user'] as int) == 1,
    text: m['text'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
  );
}
