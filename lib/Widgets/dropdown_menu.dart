import 'package:live_caption/exports.dart';

Widget customDropdownMenu({
  required String selectedValue,
  required List<String> options,
  required ValueChanged<String?> onChanged,
}) {
  return Container(
    constraints: const BoxConstraints(minWidth: 120, maxWidth: 160),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFF181D2E),
      borderRadius: BorderRadius.circular(8),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.2),
          blurRadius: 16,
          offset: const Offset(0, 0),
        ),
      ],
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        value: selectedValue,
        dropdownColor: const Color(0xFF181D2E),
        iconEnabledColor: Colors.white,
        borderRadius: BorderRadius.circular(8),
        onChanged: onChanged,
        items: options.map((String value) {
          return DropdownMenuItem<String>(
            value: value,
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          );
        }).toList(),
      ),
    ),
  );
}
