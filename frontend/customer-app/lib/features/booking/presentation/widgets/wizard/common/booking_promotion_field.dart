import 'package:caresitter_customer/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../controllers/booking_promotion_controller.dart';
import '../../../controllers/booking_wizard_controller.dart';
import '../../../controllers/booking_wizard_state.dart';
import '../../booking_price_breakdown.dart';
import 'booking_total_card.dart';
import 'wizard_card.dart';

class BookingPromotionField extends ConsumerStatefulWidget {
  const BookingPromotionField({
    super.key,
    required this.args,
    required this.estimatedAmount,
  });

  final BookingWizardArgs args;
  final num? estimatedAmount;

  @override
  ConsumerState<BookingPromotionField> createState() =>
      _BookingPromotionFieldState();
}

class _BookingPromotionFieldState extends ConsumerState<BookingPromotionField> {
  late final TextEditingController _input;

  @override
  void initState() {
    super.initState();
    _input = TextEditingController(
      text: ref.read(bookingPromotionProvider(widget.args)).code,
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flow = ref.watch(bookingWizardProvider(widget.args));
    final provider = bookingPromotionProvider(widget.args);
    final state = ref.watch(provider);
    ref.listen(provider.select((value) => value.code), (_, code) {
      if (_input.text != code) _input.text = code;
    });
    final controller = ref.read(provider.notifier);
    final locked = flow.submitting || flow.uncertain;
    final slot = flow.promotionSlot;
    final quote = state.quoteFor(slot);
    final canApply =
        !locked && !state.checking && state.hasCode && slot != null;
    final VoidCallback? apply = canApply ? () => controller.apply(slot) : null;
    final status =
        state.error ?? (quote == null ? null : 'Đã áp dụng mã ${quote.code}.');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WizardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _input,
                onChanged: controller.setCode,
                enabled: !locked,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                maxLength: BookingPromotionController.maxCodeLength,
                onSubmitted: (_) => apply?.call(),
                decoration: const InputDecoration(
                  labelText: 'Mã ưu đãi',
                  counterText: '',
                ),
              ),
              if (status != null)
                _PromotionFeedback(
                    message: status, hasError: state.error != null),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  if (state.code.isNotEmpty)
                    TextButton(
                      onPressed: locked ? null : () => controller.setCode(''),
                      child: const Text('Bỏ mã'),
                    ),
                  if (quote == null)
                    OutlinedButton(
                      onPressed: apply,
                      child: Text(
                        state.checking ? 'Đang kiểm tra…' : 'Áp dụng',
                      ),
                    ),
                ],
              ),
              if (quote != null)
                BookingPriceBreakdown(
                  grossAmount: quote.grossAmount,
                  discountAmount: quote.discountAmount,
                ),
            ],
          ),
        ),
        BookingTotalCard(
          label: quote == null ? 'Tạm tính' : 'Cần thanh toán',
          amount: quote?.customerPayableAmount ?? widget.estimatedAmount,
        ),
      ],
    );
  }
}

class _PromotionFeedback extends StatelessWidget {
  const _PromotionFeedback({required this.message, required this.hasError});

  final String message;
  final bool hasError;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: TextStyle(
                color: hasError ? AppColors.error : AppColors.primaryDark),
          ),
        ),
      );
}
