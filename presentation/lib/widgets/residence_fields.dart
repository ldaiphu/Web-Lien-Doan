import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/widgets/common.dart';
import 'package:presentation/widgets/search_pick_field.dart';
import 'package:ui_kit/ui_kit.dart';

/// "Thường trú / tạm trú" in two steps: the province first, then one of its communes. The value is
/// only set once both are picked ([Residence]).
class ResidenceFields extends StatefulWidget {
  final String? value;
  final ValueChanged<String?> onChanged;

  const ResidenceFields({super.key, required this.value, required this.onChanged});

  @override
  State<ResidenceFields> createState() => _ResidenceFieldsState();
}

class _ResidenceFieldsState extends State<ResidenceFields> {
  late String? _province = Residence.parse(widget.value).province;

  @override
  void didUpdateWidget(ResidenceFields old) {
    super.didUpdateWidget(old);
    // a value set from outside (a draft, another profile) brings its own province
    if (widget.value != old.value && widget.value != null) _province = Residence.parse(widget.value).province;
  }

  void _pickProvince(String? province) {
    if (province == _province) return;
    setState(() => _province = province);
    if (widget.value != null) widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final province = _province;
    final commune = Residence.parse(widget.value).commune;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FormRow(children: [
        SearchPickField(
          key: const ValueKey('residence-province'),
          label: 'Thường trú / tạm trú: tỉnh, thành phố',
          title: 'Thường trú / tạm trú (tỉnh, thành phố)',
          hint: 'Chọn tỉnh, thành phố trước',
          value: province,
          options: kResidenceProvinces,
          onChanged: _pickProvince,
        ),
        SearchPickField(
          key: const ValueKey('residence-commune'),
          label: 'Xã, phường, đặc khu',
          title: 'Xã, phường, đặc khu – ${province ?? ''}',
          hint: province == null ? 'Chọn tỉnh, thành phố trước' : 'Chọn xã, phường, đặc khu',
          value: commune,
          options: province == null ? const [] : communesOf(province),
          enabled: province != null,
          onChanged: (v) => widget.onChanged(v == null ? null : Residence(province, v).text),
        ),
      ]),
      if (province != null && commune == null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Chọn thêm xã, phường, đặc khu thì nơi thường trú mới được lưu.', style: AppTextStyle.small.copyWith(color: UIColor.redText)),
        ),
    ]);
  }
}
