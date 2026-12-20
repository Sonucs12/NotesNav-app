class GroveState {
  GroveState(Map<Object?, Object?> data)
      : trees = data['trees'] as int? ?? 0,
        health = data['health'] as int? ?? 100,
        water = data['water'] as int? ?? 85,
        nutrients = data['nutrients'] as int? ?? 90,
        drops = data['drops'] as int? ?? 0,
        feed = data['feed'] as int? ?? 0,
        unfinished = data['unfinished'] as int? ?? 0;

  final int trees, health, water, nutrients, drops, feed, unfinished;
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
    if (trees == 0) return 'Finish a focus session to plant your first tree.';
    if (water < 65 && canWater) return 'The soil is dry. Water your grove to bring back the leaves.';
    if (nutrients < 65 && canFeed) return 'Add nutrients to help the canopy fill out.';
    if (health < 85 && !canWater && !canFeed) return 'Finish a timer to restore growth and earn supplies.';
    if (health < 85) return 'Tend your trees or finish a focus session to restore their colour.';
    return 'Your trees are thriving. Finish another session to plant a new one.';
  }
}
