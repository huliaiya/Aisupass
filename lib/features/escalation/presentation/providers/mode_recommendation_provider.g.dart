// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mode_recommendation_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 对本机七个提权模式算出成功率排序。
///
/// 所有 ref 在第一个 await 之前取完：信号 provider 里含原生通道与长跑异步，
/// ref 被回收后再读会抛 disposed。每个信号单独容错，坏一路只让对应模式
/// 不可用，不拖垮整张表。

@ProviderFor(modeRecommendations)
const modeRecommendationsProvider = ModeRecommendationsProvider._();

/// 对本机七个提权模式算出成功率排序。
///
/// 所有 ref 在第一个 await 之前取完：信号 provider 里含原生通道与长跑异步，
/// ref 被回收后再读会抛 disposed。每个信号单独容错，坏一路只让对应模式
/// 不可用，不拖垮整张表。

final class ModeRecommendationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ModeRecommendation>>,
          List<ModeRecommendation>,
          FutureOr<List<ModeRecommendation>>
        >
    with
        $FutureModifier<List<ModeRecommendation>>,
        $FutureProvider<List<ModeRecommendation>> {
  /// 对本机七个提权模式算出成功率排序。
  ///
  /// 所有 ref 在第一个 await 之前取完：信号 provider 里含原生通道与长跑异步，
  /// ref 被回收后再读会抛 disposed。每个信号单独容错，坏一路只让对应模式
  /// 不可用，不拖垮整张表。
  const ModeRecommendationsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modeRecommendationsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modeRecommendationsHash();

  @$internal
  @override
  $FutureProviderElement<List<ModeRecommendation>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ModeRecommendation>> create(Ref ref) {
    return modeRecommendations(ref);
  }
}

String _$modeRecommendationsHash() =>
    r'91dd45666114a05ced4ac5001e690e1627b1500d';
