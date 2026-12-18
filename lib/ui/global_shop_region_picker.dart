import 'package:flutter/material.dart';

import '../domain/shop_delivery_address.dart';
import '../l10n/global_locale_controller.dart';

/// Start with the local province list or jump straight to a search result.
/// No location permission, remote geocoder or shipping inference.
class ShopRegionPicker extends StatefulWidget {
  const ShopRegionPicker({super.key, required this.regions});
  final ChinaDeliveryRegions regions;

  @override
  State<ShopRegionPicker> createState() => _ShopRegionPickerState();
}

class _ShopRegionPickerState extends State<ShopRegionPicker> {
  String? _province;
  String? _city;
  String _query = '';
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _step(String? province, String? city) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _province = province;
      _city = city;
    });
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.isNotEmpty;
    final entries = searching
        ? widget.regions.search(_query)
        : widget.regions.regions.where(
            (r) =>
                (_province == null || r.province == _province) &&
                (_city == null || r.city == _city),
          );
    final choices = <String, DeliveryRegion>{};
    for (final r in entries) {
      final name = searching
          ? deliveryRegionText(r)
          : _province == null
          ? r.province
          : _city == null
          ? r.city
          : r.district;
      choices[name] = r;
    }
    final rows = choices.entries.toList();
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            Row(
              children: [
                if (_province != null && !searching)
                  BackButton(
                    onPressed: () => _step(
                      _city != null && _city != _province ? _province : null,
                      null,
                    ),
                  ),
                Expanded(
                  child: Text(
                    searching || _province == null
                        ? context.l10n.shopRegion
                        : deliveryRegionText((
                            province: _province!,
                            city: _city ?? '',
                            district: '',
                          )),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                CloseButton(onPressed: () => Navigator.of(context).pop()),
              ],
            ),
            TextField(
              key: const Key('shop-region-search'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.l10n.shopRegionSearch,
              ),
              onChanged: (s) {
                if (_scroll.hasClients) _scroll.jumpTo(0);
                setState(() => _query = s.trim());
              },
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(child: Text(context.l10n.shopNoMatches))
                  : ListView.builder(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final item = rows[index];
                        final r = item.value;
                        final last =
                            searching ||
                            _city != null ||
                            (_province != null && r.district.isEmpty);
                        return ListTile(
                          title: Text(item.key),
                          trailing: last
                              ? null
                              : const Icon(Icons.chevron_right),
                          onTap: () {
                            if (last) {
                              Navigator.of(context).pop(r);
                            } else if (_province == null) {
                              _step(
                                r.province,
                                r.province == r.city ? r.city : null,
                              );
                            } else {
                              _step(r.province, r.city);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
