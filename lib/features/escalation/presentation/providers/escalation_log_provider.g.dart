// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'escalation_log_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(EscalationLog)
const escalationLogProvider = EscalationLogProvider._();

final class EscalationLogProvider
    extends $NotifierProvider<EscalationLog, EscalationLogState> {
  const EscalationLogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationLogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationLogHash();

  @$internal
  @override
  EscalationLog create() => EscalationLog();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EscalationLogState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EscalationLogState>(value),
    );
  }
}

String _$escalationLogHash() => r'c900c50350e3b5bd1d568c8a48c5c6722145eaa6';

abstract class _$EscalationLog extends $Notifier<EscalationLogState> {
  EscalationLogState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<EscalationLogState, EscalationLogState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<EscalationLogState, EscalationLogState>,
              EscalationLogState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
