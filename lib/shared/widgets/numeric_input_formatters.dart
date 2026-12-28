import 'package:flutter/services.dart';

/// Input formatters for numeric fields (Stage 7, A-9).
///
/// A numeric keyboard alone does not stop pasted or hardware-typed text,
/// and the stock digits-only formatter silently rejects the
/// Arabic-Indic digits (٠١٢٣٤٥٦٧٨٩) an Arabic keyboard produces. These
/// formatters normalize those digits (and the Arabic decimal separator
/// ٫) to ASCII and drop everything that is not part of a number, so what
/// the user sees is always what `int.tryParse`/`double.tryParse` reads.

String _normalizeDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660); // Arabic-Indic
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0); // Extended Arabic-Indic
    } else if (rune == 0x066B) {
      buffer.writeCharCode(0x2E); // Arabic decimal separator -> .
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

TextEditingValue _apply(String text, TextEditingValue newValue) {
  if (text == newValue.text) return newValue;
  return TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

/// Whole numbers only; Arabic-Indic digits are converted, not rejected.
class AsciiDigitsInputFormatter extends TextInputFormatter {
  const AsciiDigitsInputFormatter({this.maxLength, this.signed = false});

  final int? maxLength;
  final bool signed;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = _normalizeDigits(newValue.text);
    final negative = signed && text.trimLeft().startsWith('-');
    text = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (maxLength != null && text.length > maxLength!) {
      text = text.substring(0, maxLength);
    }
    if (negative) text = '-$text';
    return _apply(text, newValue);
  }
}

/// Decimal numbers: digits plus a single decimal point.
class DecimalInputFormatter extends TextInputFormatter {
  const DecimalInputFormatter({this.signed = false});

  final bool signed;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = _normalizeDigits(newValue.text);
    final negative = signed && text.trimLeft().startsWith('-');
    text = text.replaceAll(RegExp(r'[^0-9.]'), '');
    final firstDot = text.indexOf('.');
    if (firstDot >= 0) {
      text =
          text.substring(0, firstDot + 1) +
          text.substring(firstDot + 1).replaceAll('.', '');
    }
    if (negative) text = '-$text';
    return _apply(text, newValue);
  }
}

const asciiDigitsInputFormatter = AsciiDigitsInputFormatter();

const decimalInputFormatter = DecimalInputFormatter();

/// TCP/UDP port: at most five digits (range is validated on save).
const portInputFormatter = AsciiDigitsInputFormatter(maxLength: 5);

/// The formatter matching a numeric [keyboardType], or null for
/// non-numeric keyboards. Shared field widgets use this so a numeric
/// keyboard always implies numeric filtering.
List<TextInputFormatter>? numericInputFormattersFor(
  TextInputType? keyboardType,
) {
  if (keyboardType == null ||
      keyboardType.index != TextInputType.number.index) {
    return null;
  }
  final signed = keyboardType.signed ?? false;
  if (keyboardType.decimal ?? false) {
    return [DecimalInputFormatter(signed: signed)];
  }
  return [AsciiDigitsInputFormatter(signed: signed)];
}
