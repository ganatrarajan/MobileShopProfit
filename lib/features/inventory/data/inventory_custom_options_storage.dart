import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/auth_storage.dart';

class InventoryCustomOptionsData {
  final List<String> accessoryCategories;
  final List<String> sparePartCategories;
  final List<String> mobileBrands;
  final Map<String, List<String>> mobileModelsByBrand;

  const InventoryCustomOptionsData({
    this.accessoryCategories = const [],
    this.sparePartCategories = const [],
    this.mobileBrands = const [],
    this.mobileModelsByBrand = const {},
  });

  List<String> modelsForBrand(String brand) {
    final key = brand.trim().toLowerCase();
    if (key.isEmpty) return const [];
    return mobileModelsByBrand[key] ?? const [];
  }
}

class InventoryCustomOptionsStorage {
  static const String typeAccessoryCategory = 'accessory_category';
  static const String typeSparePartCategory = 'spare_part_category';
  static const String typeMobileBrand = 'mobile_brand';
  static const String typeMobileModel = 'mobile_model';

  final ApiClient _apiClient = ApiClient();

  Future<String> _getStorageKey() async {
    final shop = await AuthStorage().getShop();
    final shopId = shop?['id']?.toString();
    if (shopId != null && shopId.isNotEmpty) {
      return 'inventory_custom_options_shop_$shopId';
    }
    final user = await AuthStorage().getUser();
    final userId = user?['id']?.toString() ?? 'guest';
    return 'inventory_custom_options_user_$userId';
  }

  Future<Map<String, dynamic>> _readRawMap() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _getStorageKey();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  Future<void> _writeRawMap(Map<String, dynamic> map) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _getStorageKey();
    await prefs.setString(key, jsonEncode(map));
  }

  InventoryCustomOptionsData _parseMap(Map<String, dynamic> raw) {
    List<String> parseList(dynamic val) {
      if (val is List) {
        return val.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      }
      return [];
    }

    final modelsMap = <String, List<String>>{};
    final rawModels = raw[typeMobileModel];
    if (rawModels is Map) {
      rawModels.forEach((k, v) {
        final brandKey = k.toString().trim().toLowerCase();
        if (brandKey.isNotEmpty) {
          modelsMap[brandKey] = parseList(v);
        }
      });
    }

    return InventoryCustomOptionsData(
      accessoryCategories: parseList(raw[typeAccessoryCategory]),
      sparePartCategories: parseList(raw[typeSparePartCategory]),
      mobileBrands: parseList(raw[typeMobileBrand]),
      mobileModelsByBrand: modelsMap,
    );
  }

  Future<InventoryCustomOptionsData> getLocalOptions() async {
    final raw = await _readRawMap();
    return _parseMap(raw);
  }

  Future<InventoryCustomOptionsData> syncFromServer() async {
    final localRaw = await _readRawMap();
    try {
      final response = await _apiClient.get(ApiEndpoints.inventoryCustomOptions);
      if (response.success && response.data is Map) {
        final serverData = Map<String, dynamic>.from(response.data);
        final merged = <String, dynamic>{
          typeAccessoryCategory: mergeOptions(
            _toStringList(localRaw[typeAccessoryCategory]),
            _toStringList(serverData[typeAccessoryCategory]),
          ),
          typeSparePartCategory: mergeOptions(
            _toStringList(localRaw[typeSparePartCategory]),
            _toStringList(serverData[typeSparePartCategory]),
          ),
          typeMobileBrand: mergeOptions(
            _toStringList(localRaw[typeMobileBrand]),
            _toStringList(serverData[typeMobileBrand]),
          ),
          typeMobileModel: _mergeModelMaps(localRaw[typeMobileModel], serverData[typeMobileModel]),
        };
        await _writeRawMap(merged);
        return _parseMap(merged);
      }
    } catch (_) {}
    return _parseMap(localRaw);
  }

  Future<InventoryCustomOptionsData> saveCustomOption({
    required String optionType,
    String? parentKey,
    required String value,
  }) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return getLocalOptions();

    final raw = await _readRawMap();
    if (optionType == typeMobileModel) {
      final brandKey = (parentKey ?? '').trim().toLowerCase();
      if (brandKey.isNotEmpty) {
        final modelsMap = raw[typeMobileModel] is Map
            ? Map<String, dynamic>.from(raw[typeMobileModel])
            : <String, dynamic>{};
        final existing = _toStringList(modelsMap[brandKey]);
        modelsMap[brandKey] = mergeOptions([trimmed], existing);
        raw[typeMobileModel] = modelsMap;
      }
    } else {
      final existing = _toStringList(raw[optionType]);
      raw[optionType] = mergeOptions([trimmed], existing);
    }

    await _writeRawMap(raw);

    // Best-effort sync to backend for this shop account across devices
    try {
      await _apiClient.post(
        ApiEndpoints.inventoryCustomOptions,
        body: {
          'option_type': optionType,
          if (parentKey != null && parentKey.trim().isNotEmpty) 'parent_key': parentKey.trim().toLowerCase(),
          'value': trimmed,
        },
      );
    } catch (_) {}

    return _parseMap(raw);
  }

  static List<String> mergeOptions(List<String> primary, List<String> secondary) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in [...primary, ...secondary]) {
      final trimmed = item.trim();
      if (trimmed.isEmpty) continue;
      final lower = trimmed.toLowerCase();
      if (seen.add(lower)) {
        result.add(trimmed);
      }
    }
    return result;
  }

  List<String> _toStringList(dynamic val) {
    if (val is List) {
      return val.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    return [];
  }

  Map<String, List<String>> _mergeModelMaps(dynamic localVal, dynamic serverVal) {
    final result = <String, List<String>>{};
    void addFrom(dynamic source) {
      if (source is Map) {
        source.forEach((k, v) {
          final key = k.toString().trim().toLowerCase();
          if (key.isEmpty) return;
          result[key] = mergeOptions(result[key] ?? const [], _toStringList(v));
        });
      }
    }

    addFrom(localVal);
    addFrom(serverVal);
    return result;
  }
}
