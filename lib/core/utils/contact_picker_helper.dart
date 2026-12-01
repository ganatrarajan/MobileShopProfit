import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'app_feedback.dart';

class ContactPickerHelper {
  static final FlutterNativeContactPicker _picker = FlutterNativeContactPicker();

  /// Opens the native device contact/phone picker and returns normalized name & mobile.
  /// Returns null if the user cancels or if no phone number is found.
  static Future<({String name, String mobile})?> pickCustomerContact(BuildContext context) async {
    try {
      final Contact? contact = await _picker.selectPhoneNumber();
      if (contact == null) return null;

      final rawName = (contact.fullName ?? '').trim();
      final rawPhone = (contact.selectedPhoneNumber ??
              (contact.phoneNumbers != null && contact.phoneNumbers!.isNotEmpty
                  ? contact.phoneNumbers!.first
                  : ''))
          .trim();

      final normalizedPhone = normalizeMobile(rawPhone);
      if (normalizedPhone.isEmpty) {
        if (context.mounted) {
          AppFeedback.showInfo(
            context,
            title: 'No Phone Number',
            message: 'Selected contact does not have a valid phone number.',
          );
        }
        return null;
      }

      return (name: rawName, mobile: normalizedPhone);
    } catch (e) {
      if (context.mounted) {
        AppFeedback.showError(context, error: 'Unable to open contacts: $e');
      }
      return null;
    }
  }

  /// Strips spaces/symbols and trims leading +91 or 0 for 10-digit local numbers.
  static String normalizeMobile(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10 && (digits.startsWith('91') || digits.startsWith('0'))) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }
}
