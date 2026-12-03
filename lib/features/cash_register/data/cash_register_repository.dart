import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../models/cash_register_models.dart';

class CashRegisterRepository {
  final ApiClient _apiClient = ApiClient();

  CashRegisterSummary? _parseSummary(dynamic raw) {
    if (raw is Map) {
      final map = (raw.containsKey('data') && raw['data'] is Map)
          ? Map<String, dynamic>.from(raw['data'])
          : Map<String, dynamic>.from(raw);
      return CashRegisterSummary.fromJson(map);
    }
    return null;
  }

  Future<ApiResponse<CashRegisterSummary>> getSummary({
    String? date,
    String mode = 'all',
    String direction = 'all',
  }) async {
    final params = <String, String>{
      if (date != null && date.isNotEmpty) 'date': date,
      'mode': mode,
      'direction': direction,
    };
    final qs = Uri(queryParameters: params).query;
    final res = await _apiClient.get('${ApiEndpoints.cashRegisterSummary}?$qs');
    if (res.success) {
      final parsed = _parseSummary(res.data ?? res.rawJson);
      if (parsed != null) {
        return ApiResponse<CashRegisterSummary>(success: true, message: res.message, data: parsed);
      }
    }
    return ApiResponse<CashRegisterSummary>(success: false, message: res.message);
  }

  Future<ApiResponse<CashRegisterSummary>> openDay({
    String? date,
    required double openingCash,
    double openingOnline = 0.0,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.cashRegisterOpen,
      body: {
        if (date != null && date.isNotEmpty) 'register_date': date,
        'opening_cash': openingCash,
        'opening_online': openingOnline,
      },
    );
    if (res.success) {
      final parsed = _parseSummary(res.data ?? res.rawJson);
      return ApiResponse<CashRegisterSummary>(success: true, message: res.message, data: parsed);
    }
    return ApiResponse<CashRegisterSummary>(success: false, message: res.message);
  }

  Future<ApiResponse<CashRegisterSummary>> addTransaction({
    String? date,
    required String type,
    required double amount,
    String? category,
    String? notes,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.cashRegisterTransactions,
      body: {
        if (date != null && date.isNotEmpty) 'transaction_date': date,
        'type': type,
        'amount': amount,
        if (category != null && category.isNotEmpty) 'category': category,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
    );
    if (res.success) {
      final parsed = _parseSummary(res.data ?? res.rawJson);
      return ApiResponse<CashRegisterSummary>(success: true, message: res.message, data: parsed);
    }
    return ApiResponse<CashRegisterSummary>(success: false, message: res.message);
  }

  Future<ApiResponse<CashRegisterSummary>> deleteTransaction(int id) async {
    final res = await _apiClient.delete('${ApiEndpoints.cashRegisterTransactions}/$id');
    if (res.success) {
      final parsed = _parseSummary(res.data ?? res.rawJson);
      return ApiResponse<CashRegisterSummary>(success: true, message: res.message, data: parsed);
    }
    return ApiResponse<CashRegisterSummary>(success: false, message: res.message);
  }

  Future<ApiResponse<CashRegisterSummary>> closeDay({
    String? date,
    required double actualClosingCash,
    Map<String, int>? denominations,
    String? closingNotes,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.cashRegisterClose,
      body: {
        if (date != null && date.isNotEmpty) 'register_date': date,
        'actual_closing_cash': actualClosingCash,
        if (denominations != null) 'denominations': denominations,
        if (closingNotes != null && closingNotes.isNotEmpty) 'closing_notes': closingNotes,
      },
    );
    if (res.success) {
      final parsed = _parseSummary(res.data ?? res.rawJson);
      return ApiResponse<CashRegisterSummary>(success: true, message: res.message, data: parsed);
    }
    return ApiResponse<CashRegisterSummary>(success: false, message: res.message);
  }

  Future<ApiResponse<CashRegisterSummary>> reopenDay({
    String? date,
    required String securityPin,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.cashRegisterReopen,
      body: {
        if (date != null && date.isNotEmpty) 'register_date': date,
        'security_pin': securityPin,
      },
    );
    if (res.success) {
      final parsed = _parseSummary(res.data ?? res.rawJson);
      return ApiResponse<CashRegisterSummary>(success: true, message: res.message, data: parsed);
    }
    return ApiResponse<CashRegisterSummary>(success: false, message: res.message);
  }

  Future<ApiResponse<CashHistoryResponse>> getHistory({
    String? dateFrom,
    String? dateTo,
    int page = 1,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'per_page': '20',
      if (dateFrom != null && dateFrom.isNotEmpty) 'date_from': dateFrom,
      if (dateTo != null && dateTo.isNotEmpty) 'date_to': dateTo,
    };
    final qs = Uri(queryParameters: params).query;
    final res = await _apiClient.get('${ApiEndpoints.cashRegisterHistory}?$qs');
    if (res.success) {
      final rawMap = res.rawJson ?? {};
      final rawList = rawMap['data'] is List ? rawMap['data'] as List : (res.data is List ? res.data as List : []);
      final sessions = rawList
          .map((e) => CashRegisterSession.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final meta = rawMap['meta'] is Map ? Map<String, dynamic>.from(rawMap['meta']) : {};
      return ApiResponse<CashHistoryResponse>(
        success: true,
        message: res.message,
        data: CashHistoryResponse(
          sessions: sessions,
          currentPage: meta['current_page'] is int ? meta['current_page'] : 1,
          lastPage: meta['last_page'] is int ? meta['last_page'] : 1,
          total: meta['total'] is int ? meta['total'] : sessions.length,
        ),
      );
    }
    return ApiResponse<CashHistoryResponse>(success: false, message: res.message);
  }
}
