import 'dart:convert';

import 'package:flutter/services.dart';

typedef DeliveryRegion = ({String province, String city, String district});
typedef PastedAddress = ({
  String name,
  String phone,
  DeliveryRegion region,
  String detail,
});

String deliveryRegionText(DeliveryRegion region) => [
  region.province,
  if (region.city != region.province) region.city,
  region.district,
].where((s) => s.isNotEmpty).join(' ');

/// Only administrative divisions are cached. Recipient details never leave
/// the editor before the user saves the form.
class ChinaDeliveryRegions {
  ChinaDeliveryRegions._(this.regions);
  final List<DeliveryRegion> regions;
  static ChinaDeliveryRegions? _cached;

  static Future<ChinaDeliveryRegions> load() async =>
      _cached ??= ChinaDeliveryRegions.decode(
        await rootBundle.loadString('assets/china_regions.json'),
      );

  factory ChinaDeliveryRegions.decode(String data) {
    final json = jsonDecode(data) as Map;
    final provinces = json['provinces'] as Map;
    final cities = json['cities'] as Map;
    final areas = (json['areas'] as Map).cast<String, String>();
    final regions = <DeliveryRegion>[];
    for (final entry in areas.entries) {
      final code = entry.key;
      final province = provinces['${code.substring(0, 2)}0000'] as String?;
      final city = cities['${code.substring(0, 4)}00'] as String?;
      if (province == null || city == null) continue;
      final municipal = city == '市辖区' || city == '县';
      final direct = city.contains('直辖县级');
      regions.add((
        province: province,
        city: municipal
            ? province
            : direct
            ? entry.value
            : city,
        district: direct || entry.value == '市辖区' ? '' : entry.value,
      ));
    }
    return ChinaDeliveryRegions._(List.unmodifiable(regions));
  }

  // Omit only common administrative suffixes, never infer a province from
  // a district alone (e.g. 朝阳区). Detail and building numbers are preserved.
  static final _suffix = RegExp(r'(?:特别行政区|壮族自治区|回族自治区|维吾尔自治区|自治区|[省市区县])$');
  static String _short(String s) {
    final base = s.replaceFirst(_suffix, '');
    return base.length >= 2 ? base : s;
  }

  static String _trimStart(String value) =>
      value.replaceFirst(RegExp(r'^[\s,，;；、:/：]+'), '');

  static String? _remove(String text, String place) {
    if (text.isEmpty || text.codeUnitAt(0) != place.codeUnitAt(0)) return null;
    if (text.startsWith(place)) return _trimStart(text.substring(place.length));
    final short = _short(place);
    if (text.startsWith(short)) return _trimStart(text.substring(short.length));
    return null;
  }

  // Build the search index only when the picker is used. Reuse it when the
  // soft keyboard resizes the sheet and on subsequent keystrokes.
  late final _index = [
    for (final r in regions)
      (
        region: r,
        label: deliveryRegionText(r).replaceAll(' ', ''),
        short:
            _short(r.province) +
            (r.city == r.province ? '' : _short(r.city)) +
            r.district,
      ),
  ];

  Iterable<DeliveryRegion> search(String query) {
    final key = query.replaceAll(RegExp(r'\s+'), '');
    return _index
        .where((item) => item.label.contains(key) || item.short.contains(key))
        .map((item) => item.region);
  }

  PastedAddress? parse(String input) {
    if (input.isEmpty || input.length > 800) return null;
    final text = input
        .replaceAll(
          RegExp(
            r'(?:收货人姓名|收货人|收件人|联系人|姓名|联系手机|联系电话|手机号码?|电话|所在地区|收货地址|详细地址|地址)\s*[:：]',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[\r\n,，;；、\t]+'), ' ')
        .replaceAll(RegExp(r' +'), ' ')
        .trim();
    final matches = RegExp(
      r'(?<![0-9])(?:\+?86[ -]?)?(1[3-9][0-9][ -]?[0-9]{4}[ -]?[0-9]{4})(?![0-9])',
    ).allMatches(text);
    if (matches.length != 1) return null;
    final phone = matches.single;
    final left = text.substring(0, phone.start).trim();
    final right = text.substring(phone.end).trim();
    bool validName(String s) => RegExp(
      r'^[\u3400-\u9fffA-Za-z·.][\u3400-\u9fffA-Za-z·. -]{0,39}$',
    ).hasMatch(s);
    final candidates = <(String, String)>[];
    if (validName(left)) candidates.add((left, right));
    if (validName(right)) candidates.add((right, left));
    if (left.isEmpty || right.isEmpty) {
      final block = left.isEmpty ? right : left;
      final split = block.indexOf(' ');
      if (split > 0) {
        candidates.add((block.substring(0, split), block.substring(split + 1)));
        final last = block.lastIndexOf(' ');
        candidates.add((block.substring(last + 1), block.substring(0, last)));
      }
    }
    for (final (name, address) in candidates) {
      if (!validName(name) || address.isEmpty) continue;
      final matches = <({DeliveryRegion region, String detail})>[];
      for (final region in regions) {
        final tail = _remove(address, region.province);
        String? detail;
        if (region.province == region.city) {
          if (tail == null) continue;
          detail = _remove(tail, region.city) ?? tail;
          if (detail.startsWith('市辖区')) {
            detail = _trimStart(detail.substring(3));
          }
        } else {
          detail = _remove(tail ?? address, region.city);
        }
        if (detail == null) continue;
        if (region.district.isNotEmpty) {
          detail = _remove(detail, region.district);
        }
        if (detail == null || detail.isEmpty || detail.length > 500) continue;
        matches.add((region: region, detail: detail));
        if (matches.length > 1) break;
      }
      if (matches.length == 1) {
        return (
          name: name,
          phone: phone.group(1)!.replaceAll(RegExp(r'[ -]'), ''),
          region: matches.single.region,
          detail: matches.single.detail,
        );
      }
    }
    return null;
  }
}
