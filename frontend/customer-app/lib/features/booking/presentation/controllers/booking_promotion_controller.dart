import 'package:caresitter_customer/core/api/api_cancellation.dart';
import 'package:caresitter_customer/core/auth/auth_session_scope.dart';
import 'package:caresitter_customer/core/error/app_exception.dart';
import 'package:caresitter_customer/features/promotions/data/models/promotion_quote_model.dart';
import 'package:caresitter_customer/features/promotions/data/repositories/promotion_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'booking_promotion_state.dart';
import 'booking_wizard_state.dart';

final bookingPromotionProvider = AutoDisposeNotifierProvider.family<
    BookingPromotionController,
    BookingPromotionState,
    BookingWizardArgs>(BookingPromotionController.new);

class BookingPromotionController extends AutoDisposeFamilyNotifier<
    BookingPromotionState, BookingWizardArgs> {
  late AuthSessionScope _session;
  ApiCancellation? _request;
  static const maxCodeLength = 50;

  @override
  BookingPromotionState build(BookingWizardArgs arg) {
    _session = AuthSessionScope.watch(ref);
    ref.onDispose(_cancelRequest);
    return const BookingPromotionState();
  }

  void setCode(String code) {
    if (state.code == code) return;
    _cancelRequest();
    state = BookingPromotionState(code: code);
  }

  void requireReapply(String message) {
    if (!state.hasCode) return;
    _cancelRequest();
    state = BookingPromotionState(code: state.code, error: message);
  }

  Future<void> apply(PromotionBookingSlot slot) async {
    final session = _session;
    if (!session.isCurrent || state.checking || !state.hasCode) return;
    final input = state.code;
    final code = input.trim().toUpperCase();
    if (code.length > maxCodeLength) {
      requireReapply('Mã ưu đãi chỉ được tối đa $maxCodeLength ký tự.');
      return;
    }

    final request = ApiCancellation();
    _request = request;
    bool current() => identical(_request, request) && session.isCurrent;
    state = BookingPromotionState(code: input, checking: true);
    try {
      final quote = await ref
          .read(promotionRepositoryProvider)
          .preview(code, slot, request);
      if (current()) {
        state =
            BookingPromotionState(code: quote.code, quote: quote, slot: slot);
      }
    } on AppApiException catch (error) {
      if (current()) {
        state = BookingPromotionState(
            code: input, error: error.isCancelled ? null : error.message);
      }
    } on FormatException {
      if (current()) {
        state = BookingPromotionState(
            code: input,
            error: 'Chưa kiểm tra được mã ưu đãi. Vui lòng thử lại.');
      }
    } finally {
      if (identical(_request, request)) _request = null;
    }
  }

  void _cancelRequest() {
    _request?.cancel();
    _request = null;
  }
}
