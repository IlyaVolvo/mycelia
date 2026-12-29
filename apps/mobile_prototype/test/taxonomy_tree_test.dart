import 'package:flutter_test/flutter_test.dart';
import 'package:mycelia_mobile_prototype/state/demo_state.dart';

void main() {
  test('starter taxonomy defines a mushroom tree with nested species branches', () {
    final state = DemoState();

    expect(state.taxonomyRoots, isNotEmpty);
    expect(state.taxonomyRoots.first.name, 'Mushrooms');
    expect(state.taxonomyRoots.first.children.map((node) => node.name), containsAll(['Boletes', 'Chanterelles', 'Slippery Jack']));
    expect(
      state.taxonomyRoots.first.children.first.children,
      isNotEmpty,
    );
  });
}
