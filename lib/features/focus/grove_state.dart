import 'package:flutter/foundation.dart';

class GroveState {
  GroveState(Map<Object?, Object?> data)
      : social = List<int>.unmodifiable(data['social'] as List? ?? const []),
        greenDays = data['greenDays'] as int? ?? 0,
        trees = data['trees'] as int? ?? 0,
        health = data['health'] as int? ?? 100,
        water = data['water'] as int? ?? 85,
        nutrients = data['nutrients'] as int? ?? 90,
        drops = data['drops'] as int? ?? 0,
        feed = data['feed'] as int? ?? 0,
        unfinished = data['unfinished'] as int? ?? 0;

  final int trees, health, water, nutrients, drops, feed, unfinished;
  final List<int> social;
  final int greenDays;
  @override
  bool operator ==(Object other) => identical(this, other) || other is GroveState &&
    other.trees == trees && other.health == health && other.water == water &&
    other.nutrients == nutrients && other.drops == drops && other.feed == feed &&
    other.unfinished == unfinished && other.greenDays == greenDays &&
    listEquals(other.social, social);

  @override
  int get hashCode => Object.hash(trees, health, water, nutrients, drops, feed,
    unfinished, greenDays, Object.hashAll(social));

  int get completed => trees - greenDays;
  bool get tracked => social.length == 4;
  int get points => tracked
      ? (2 * (social[0] + social[1] + social[2]) + social[3] + 59999) ~/ 60000 : 0;
  String get outlook {
    if (!tracked) return 'Enable Usage Access in Focus Mode to grow trees from low-use days.';
    if (points <= 60) return 'On track for a new tree tomorrow.';
    if (points <= 120) return 'No bonus today. Your leaves are safe through 120 points.';
    return 'High use today. Water your trees or finish a focus timer to recover.';
  }
  static const plotSize = 9;
  int get plots => trees == 0 ? 1 : (trees + plotSize - 1) ~/ plotSize;
  int inPlot(int index) => (trees - index * plotSize).clamp(0, plotSize).toInt();
  bool get canWater => trees > 0 && water < 100 && drops > 0;
  bool get canFeed => trees > 0 && nutrients < 100 && feed > 0;
  String get status {
    if (trees == 0) return 'Ready to plant';
    if (health >= 85) return 'Thriving';
    if (health >= 65) return 'Healthy';
    if (health >= 40) return 'Wilting';
    return 'Dry';
  }

  String get advice {
    if (trees == 0) return 'Complete a timer or keep social use low for a day to plant your first tree.';
    if (water < 65 && canWater) return 'The soil is dry. Water your grove to bring back the leaves.';
    if (nutrients < 65 && canFeed) return 'Add nutrients to help the canopy fill out.';
    if (health < 85 && !canWater && !canFeed) return 'Finish a timer to restore growth and earn supplies.';
    if (health < 85) return 'Tend your trees or finish a focus session to restore their colour.';
    return 'Your trees are thriving. Finish another session to plant a new one.';
  }
}
