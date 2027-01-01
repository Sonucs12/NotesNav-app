import 'package:flutter/foundation.dart';

/// Immutable persisted native snapshot. Growth is measured in timer milliseconds,
/// not a weighted score; no UI widget is responsible for granting rewards.
class GroveState {
  GroveState(Map<Object?, Object?> data)
      : social = List<int>.unmodifiable(data['social'] as List? ?? const []),
        greenDays = _number(data, 'greenDays'),
        trees = _number(data, 'trees'),
        legacyTrees = _number(data, 'legacyTrees', _number(data, 'trees')),
        growthMs = _number(data, 'growthMs'),
        socialGrowthMs = _number(data, 'socialGrowthMs'),
        completed = _number(data, 'focusCompletions',
          (_number(data, 'trees') - _number(data, 'greenDays')).clamp(0, 1 << 31).toInt()),
        health = _number(data, 'health', 100).clamp(0, 100).toInt(),
        drops = _number(data, 'drops'),
        feed = _number(data, 'feed'),
        unfinished = _number(data, 'unfinished');

  static int _number(Map<Object?, Object?> data, String key, [int fallback = 0]) =>
      ((data[key] as num?)?.toInt() ?? fallback).clamp(0, 0x7fffffffffffffff).toInt();

  final int trees, legacyTrees, growthMs, socialGrowthMs, completed, health, drops, feed, unfinished;
  final List<int> social;
  final int greenDays;

  @override
  bool operator ==(Object other) => identical(this, other) || other is GroveState &&
      other.trees == trees && other.legacyTrees == legacyTrees &&
      other.growthMs == growthMs && other.socialGrowthMs == socialGrowthMs && other.completed == completed &&
      other.health == health && other.drops == drops && other.feed == feed &&
      other.unfinished == unfinished && other.greenDays == greenDays &&
      listEquals(other.social, social);

  @override
  int get hashCode => Object.hash(trees, legacyTrees, growthMs, socialGrowthMs, completed, health, drops,
      feed, unfinished, greenDays, Object.hashAll(social));

  bool get tracked => social.length == 4;
  int get socialMs => tracked ? social.fold(0, (sum, time) => sum + time) : 0;
  String get outlook {
    if (!tracked) return 'Enable Usage Access to earn growth from less social media use.';
    if (socialMs < 30 * 60000) return 'Stay under 30 minutes today to earn 30 minutes of tree growth tomorrow.';
    if (socialMs <= 60 * 60000) return 'Within the 1-hour daily target. Earn 15 minutes of tree growth tomorrow.';
    if (socialMs <= 120 * 60000) return 'Above the daily target. No extra growth today.';
    if (socialMs <= 180 * 60000) return 'Over 2 hours today. Your tree loses 5% health.';
    return 'Over 3 hours today. Your tree loses 10% health in total.';
  }

  bool get canWater => health < 100 && drops > 0;
  bool get canFeed => health < 100 && feed > 0;
  String get status {
    if (health == 100) return 'Healthy';
    if (health >= 85) return 'Slightly dry';
    if (health >= 65) return 'Needs water';
    if (health >= 40) return 'Very dry';
    return 'Dry';
  }

  String get advice {
    if (health < 85 && (canWater || canFeed)) return 'Use your care supplies to help the leaves recover.';
    if (health < 100) return 'Focus without breaks to gradually restore the leaves.';
    return 'Keep focusing and limit social media to grow your tree. Water and plant food are used when health drops.';
  }
}

/// A local projection may show elapsed minutes since the last native checkpoint,
/// but never writes rewards, consumes supplies, or alters persisted health.
class GrovePresentation {
  GrovePresentation(this.state, {int? projectedMs})
      : growthMs = (projectedMs ?? state.growthMs) > state.growthMs
          ? projectedMs! : state.growthMs;

  static const matureMinutes = 300;
  static const matureMs = matureMinutes * 60000;
  static const plotSize = 3;
  final GroveState state;
  final int growthMs;

  int get trees => state.trees + growthMs ~/ matureMs - state.growthMs ~/ matureMs;
  int get minutes => growthMs ~/ 60000;
  int get currentMinutes => (growthMs % matureMs) ~/ 60000;
  double get fraction => (growthMs % matureMs) / matureMs;
  String get stage => currentMinutes < 30 ? 'Small tree' :
      currentMinutes < 120 ? 'Young tree' : 'Growing tree';
  int get nextStageMinutes => currentMinutes < 30 ? 30 :
      currentMinutes < 120 ? 120 : matureMinutes;
  int get plots => (trees + 1 + plotSize - 1) ~/ plotSize;
  int inPlot(int index) => (trees - index * plotSize).clamp(0, plotSize).toInt();
  bool growingInPlot(int index) => index == plots - 1;
}
