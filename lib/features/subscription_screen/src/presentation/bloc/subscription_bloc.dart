import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schat/core/storage/storage_service.dart';
import 'package:schat/features/subscription_screen/src/domain/models/enroll_subscription_request.dart';
import 'package:schat/features/subscription_screen/src/domain/models/coupon_model.dart';
import 'package:schat/features/subscription_screen/src/domain/repositories/subscription_repository.dart';
import 'package:schat/injection.dart';
import 'subscription_event.dart';
import 'subscription_state.dart';

class SubscriptionBloc extends Bloc<SubscriptionEvent, SubscriptionState> {
  final SubscriptionRepository _subscriptionRepository;
  SubscriptionLoaded? _lastLoadedState;
  String _pendingPlanId = '';
  String _pendingPlanName = '';
  String? _pendingCouponCode;

  SubscriptionBloc({SubscriptionRepository? subscriptionRepository})
      : _subscriptionRepository = subscriptionRepository ?? getIt<SubscriptionRepository>(),
        super(const SubscriptionInitial()) {
    on<LoadPlansEvent>(_onLoadPlans);
    on<SelectPlanEvent>(_onSelectPlan);
    on<ApplyCouponEvent>(_onApplyCoupon);
    on<RemoveCouponEvent>(_onRemoveCoupon);
    on<InitiatePaymentEvent>(_onInitiatePayment);
    on<RazorpayPaymentSuccessEvent>(_onRazorpayPaymentSuccess);
    on<RazorpayPaymentFailedEvent>(_onRazorpayPaymentFailed);
    on<ConfirmPaymentLinkSuccessEvent>(_onConfirmPaymentLinkSuccess);
    on<ConfirmSubscriptionEvent>(_onConfirmSubscription);
  }

  Future<void> _onLoadPlans(LoadPlansEvent event, Emitter<SubscriptionState> emit) async {
    emit(const SubscriptionLoading());
    final plansResult = await _subscriptionRepository.getSubscriptionPlans();
    final couponsResult = await _subscriptionRepository.getCoupons();

    List<CouponModel> coupons = [];
    couponsResult.when(
      success: (list) => coupons = list,
      failure: (msg, code) => coupons = [],
    );

    plansResult.when(
      success: (plans) {
        final loaded = SubscriptionLoaded(
          plans: plans,
          selectedIndex: 0,
          availableCoupons: coupons,
        );
        _lastLoadedState = loaded;
        emit(loaded);
      },
      failure: (message, statusCode) {
        emit(SubscriptionFailure(error: message));
      },
    );
  }

  Future<void> _onSelectPlan(SelectPlanEvent event, Emitter<SubscriptionState> emit) async {
    final currentState = state;
    if (currentState is SubscriptionLoaded) {
      if (event.planIndex < 0 || event.planIndex >= currentState.plans.length) return;
      final newPlan = currentState.plans[event.planIndex];

      // Re-validate coupon against newly selected plan if already applied
      if (currentState.appliedCoupon != null) {
        emit(currentState.copyWith(
          selectedIndex: event.planIndex,
          isValidatingCoupon: true,
          clearCouponError: true,
        ));

        final couponResult = await _subscriptionRepository.validateCoupon(
          currentState.appliedCoupon!.code,
          newPlan.id,
        );

        couponResult.when(
          success: (val) {
            emit(currentState.copyWith(
              selectedIndex: event.planIndex,
              appliedCoupon: val,
              isValidatingCoupon: false,
              clearCouponError: true,
            ));
          },
          failure: (msg, _) {
            emit(currentState.copyWith(
              selectedIndex: event.planIndex,
              clearCoupon: true,
              isValidatingCoupon: false,
              couponError: msg,
            ));
          },
        );
      } else {
        emit(currentState.copyWith(
          selectedIndex: event.planIndex,
          clearCouponError: true,
        ));
      }
    }
  }

  Future<void> _onApplyCoupon(ApplyCouponEvent event, Emitter<SubscriptionState> emit) async {
    final currentState = state;
    if (currentState is SubscriptionLoaded) {
      final selectedPlan = currentState.selectedPlan;
      if (selectedPlan == null) return;

      final cleanCode = event.couponCode.trim();
      if (cleanCode.isEmpty) {
        emit(currentState.copyWith(couponError: 'Please enter a valid coupon code'));
        return;
      }

      emit(currentState.copyWith(
        isValidatingCoupon: true,
        clearCouponError: true,
      ));

      final result = await _subscriptionRepository.validateCoupon(
        cleanCode,
        selectedPlan.id,
      );

      result.when(
        success: (val) {
          emit(currentState.copyWith(
            appliedCoupon: val,
            isValidatingCoupon: false,
            clearCouponError: true,
          ));
        },
        failure: (msg, _) {
          emit(currentState.copyWith(
            isValidatingCoupon: false,
            couponError: msg,
          ));
        },
      );
    }
  }

  void _onRemoveCoupon(RemoveCouponEvent event, Emitter<SubscriptionState> emit) {
    final currentState = state;
    if (currentState is SubscriptionLoaded) {
      emit(currentState.copyWith(clearCoupon: true, clearCouponError: true));
    }
  }

  Future<void> _onInitiatePayment(InitiatePaymentEvent event, Emitter<SubscriptionState> emit) async {
    final currentState = state;
    if (currentState is SubscriptionLoaded) {
      final selectedPlan = currentState.selectedPlan;
      if (selectedPlan == null) return;

      final couponCode = currentState.appliedCoupon?.code;
      final finalAmount = currentState.finalPrice;

      // Handle 100% discount free plan
      if (finalAmount <= 0) {
        emit(SubscriptionConfirming(
          plans: currentState.plans,
          selectedIndex: currentState.selectedIndex,
          appliedCoupon: currentState.appliedCoupon,
        ));

        final enrollRes = await _subscriptionRepository.enrollSubscription(
          EnrollSubscriptionRequest(
            planId: selectedPlan.id,
            promoCode: couponCode ?? '',
            paymentRecordId: 'COUPON_100_FREE',
          ),
        );

        await enrollRes.when(
          success: (sub) async {
            final isFree = selectedPlan.price <= 0 &&
                selectedPlan.name.trim().toLowerCase() == 'free';
            try {
              final storage = getIt<StorageService>();
              await storage.saveIsSubscribed(!isFree);
              await storage.saveSubscriptionType(selectedPlan.name);
              if (sub.endDate.isNotEmpty) {
                await storage.saveSubscriptionExpiresAt(sub.endDate);
              }
            } catch (_) {}
            emit(SubscriptionSuccess(
              isFreePlan: isFree,
              planName: selectedPlan.name,
            ));
          },
          failure: (err, _) {
            emit(SubscriptionFailure(error: err));
            emit(currentState);
          },
        );
        return;
      }

      emit(currentState.copyWith(isProcessingPayment: true));

      final orderResult = await _subscriptionRepository.createRazorpayOrder(
        planId: selectedPlan.id,
        couponCode: couponCode,
      );

      orderResult.when(
        success: (order) {
          _lastLoadedState = currentState.copyWith(isProcessingPayment: false);
          _pendingPlanId = selectedPlan.id;
          _pendingPlanName = selectedPlan.name;
          _pendingCouponCode = couponCode;
          emit(_lastLoadedState!);
          emit(SubscriptionPaymentReady(
            order: order,
            plan: selectedPlan,
            finalAmount: finalAmount,
            couponCode: couponCode,
          ));
        },
        failure: (err, _) {
          _lastLoadedState = currentState.copyWith(isProcessingPayment: false);
          emit(SubscriptionFailure(error: err));
          emit(_lastLoadedState!);
        },
      );
    }
  }

  Future<void> _onRazorpayPaymentSuccess(
    RazorpayPaymentSuccessEvent event,
    Emitter<SubscriptionState> emit,
  ) async {
    String planId = _pendingPlanId;
    String planName = _pendingPlanName;
    String? couponCode = _pendingCouponCode;

    final currentState = state;
    if (currentState is SubscriptionPaymentReady) {
      planId = currentState.plan.id;
      planName = currentState.plan.name;
      couponCode = currentState.couponCode;
    }

    if (_lastLoadedState != null) {
      emit(SubscriptionConfirming(
        plans: _lastLoadedState!.plans,
        selectedIndex: _lastLoadedState!.selectedIndex,
        appliedCoupon: _lastLoadedState!.appliedCoupon,
      ));
    } else {
      emit(const SubscriptionLoading());
    }

    final verifyResult = await _subscriptionRepository.verifyRazorpayPayment(
      planId: planId,
      orderId: event.orderId,
      paymentId: event.paymentId,
      signature: event.signature,
      couponCode: couponCode,
    );

    await verifyResult.when(
      success: (subscription) async {
        try {
          final storage = getIt<StorageService>();
          await storage.saveIsSubscribed(true);
          if (planName.isNotEmpty) {
            await storage.saveSubscriptionType(planName);
          }
          if (subscription.endDate.isNotEmpty) {
            await storage.saveSubscriptionExpiresAt(subscription.endDate);
          }
        } catch (_) {}
        emit(const SubscriptionSuccess());
      },
      failure: (message, statusCode) {
        emit(SubscriptionFailure(error: 'Payment verification failed: $message'));
        if (_lastLoadedState != null) {
          emit(_lastLoadedState!.copyWith(isProcessingPayment: false));
        } else {
          add(const LoadPlansEvent());
        }
      },
    );
  }

  Future<void> _onConfirmPaymentLinkSuccess(
    ConfirmPaymentLinkSuccessEvent event,
    Emitter<SubscriptionState> emit,
  ) async {
    emit(const SubscriptionLoading());
    final enrollRes = await _subscriptionRepository.enrollSubscription(
      EnrollSubscriptionRequest(
        planId: event.plan.id,
        promoCode: event.promoCode ?? '',
        paymentRecordId: event.paymentRecordId ?? 'RZP_LINK_PAYMENT',
      ),
    );

    await enrollRes.when(
      success: (subscription) async {
        try {
          final storage = getIt<StorageService>();
          await storage.saveIsSubscribed(true);
          await storage.saveSubscriptionType(event.plan.name);
          if (subscription.endDate.isNotEmpty) {
            await storage.saveSubscriptionExpiresAt(subscription.endDate);
          }
        } catch (_) {}
        emit(const SubscriptionSuccess());
      },
      failure: (message, statusCode) {
        emit(SubscriptionFailure(error: message));
        add(const LoadPlansEvent());
      },
    );
  }

  void _onRazorpayPaymentFailed(
    RazorpayPaymentFailedEvent event,
    Emitter<SubscriptionState> emit,
  ) {
    emit(SubscriptionFailure(error: event.error));
    if (_lastLoadedState != null) {
      emit(_lastLoadedState!.copyWith(isProcessingPayment: false));
    } else {
      add(const LoadPlansEvent());
    }
  }

  Future<void> _onConfirmSubscription(
    ConfirmSubscriptionEvent event,
    Emitter<SubscriptionState> emit,
  ) async {
    add(const InitiatePaymentEvent());
  }
}
