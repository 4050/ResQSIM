import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/features/settings/role_view_model.dart';
import 'package:resqsim/platform/platform.dart';

void main() {
  for (final role in [AppRole.monitor, AppRole.ventilator]) {
    test('invitation survives choosing $role and clears on exit', () {
      final model = RoleViewModel(Browser(), '123456');
      addTearDown(model.dispose);
      final roles = <AppRole?>[];
      model.addListener(() => roles.add(model.role));
      model.choose(role);
      expect(model.invitation, '123456');
      model.choose(null);
      expect(model.invitation, isNull);
      expect(roles, [role, null]);
    });
  }

  test('instructor does not reuse an incoming device invitation', () {
    final model = RoleViewModel(Browser(), '123456');
    addTearDown(model.dispose);
    model.choose(AppRole.instructor);
    expect(model.invitation, isNull);
  });

  test('changing monitor preserves the inherited ventilator style across launches', () {
    final preferences = Browser()..monitorMode = 'transport';
    final model = RoleViewModel(preferences);
    addTearDown(model.dispose);
    model.selectMonitor('pulse');
    final restored = RoleViewModel(preferences);
    addTearDown(restored.dispose);
    expect(restored.monitorMode, 'pulse');
    expect(restored.ventMode, 'transport');
    restored.selectVent('native');
    expect(preferences.ventMode, 'native');
    expect(restored.monitorMode, 'pulse');
  });
}
