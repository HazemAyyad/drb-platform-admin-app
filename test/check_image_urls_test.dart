import 'package:doctorbike/features/admin/checks/data/models/check_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const frontUrl =
      'https://retail-platform.example/api/platform-media/store/front.jpg';
  const backUrl =
      'https://retail-platform.example/api/platform-media/store/back.jpg';

  for (final frontField in ['front_image', 'img']) {
    test('preserves complete image URLs from $frontField and back_image', () {
      final result = CheckModel.fromJson(
        {frontField: frontUrl, 'back_image': backUrl},
        frontImg: 'public/CheckImages/front',
        backImg: 'public/CheckImages/back',
      );

      expect(result.frontImage, frontUrl);
      expect(result.backImage, backUrl);
    });
  }

  test('resolves legacy filenames and preserves relative media paths', () {
    final result = CheckModel.fromJson(
      {
        'front_image': 'no image',
        'img': 'front.jpg',
        'back_image': '/public/OutgoingChecksImages/back/back.jpg',
      },
      frontImg: 'public/OutgoingChecksImages/',
      backImg: 'public/OutgoingChecksImages/back',
    );

    expect(result.frontImage, endsWith('/OutgoingChecksImages/front.jpg'));
    expect(result.backImage, endsWith('/OutgoingChecksImages/back/back.jpg'));
  });

  test('omits missing images', () {
    final result = CheckModel.fromJson(
      {'front_image': '  ', 'back_image': 'no image'},
      frontImg: 'public/IncomingCheckImages/front',
      backImg: 'public/IncomingCheckImages/back',
    );

    expect(result.frontImage, isNull);
    expect(result.backImage, isNull);
  });
}
