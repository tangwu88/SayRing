import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/domain/shop_delivery_address.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChinaDeliveryRegions regions;
  setUpAll(() async {
    regions = await ChinaDeliveryRegions.load();
  });

  test('split labelled recipient lines and keep exact street details', () {
    final result = regions.parse(
      '收货人：小林\n手机号码：+86 138-0000-0000\n所在地区：广东省 深圳市 南山区\n详细地址：示例路 8 号 A座-202',
    );
    expect(result, (
      name: '小林',
      phone: '13800000000',
      region: (province: '广东省', city: '深圳市', district: '南山区'),
      detail: '示例路 8 号 A座-202',
    ));
  });
  test(
    'handles compact Chinese addresses and does not repeat the direct municipality',
    () {
      for (final line in [
        '小林，13800000000，北京市朝阳区测试街100号',
        '小林 138 0000 0000 北京市北京市朝阳区测试街100号',
        '北京 朝阳区 测试街100号 小林 13800000000',
        '北京市 市辖区 朝阳区 测试街100号 13800000000 小林',
        '13800000000 小林 北京朝阳区测试街100号',
      ]) {
        final result = regions.parse(line);
        expect(result, isNotNull, reason: line);
        expect(deliveryRegionText(result!.region), '北京市 朝阳区');
        expect(result.detail, '测试街100号');
        expect(result.name, '小林');
      }
    },
  );
  test(
    'city without province, regional aliases and district search use the local table',
    () {
      final city = regions.parse('林女士 13800000000 深圳市南山区模拟路8号');
      expect(city?.region.province, '广东省');
      final area = regions.parse('林女士 13800000000 广西 南宁市 青秀区 模拟路8号');
      expect(area?.region.province, '广西壮族自治区');
      expect(regions.search('深圳 南山').single.district, '南山区');
      expect(regions.search('朝阳区').length, greaterThan(1));
    },
  );
  test(
    'incomplete or ambiguous clipboard content is ignored, never partially applied',
    () {
      for (final line in [
        '',
        '验证码 123456',
        '林女士 138****0000 深圳市南山区模拟路8号',
        '林女士 13800000000 朝阳区模拟路8号',
        '13800000000 北京市朝阳区模拟路8号',
        '小林 13800000000 上海市浦东新区',
        '小林 13800000000 13900000000 深圳市南山区示例路',
        '小林 13800000000 广东省无此市南山区示例路8号',
        "小林 13800000000 北京市朝阳区${'X' * 801}",
      ]) {
        expect(
          regions.parse(line),
          isNull,
          reason: line.length > 100 ? 'long' : line,
        );
      }
    },
  );
}
