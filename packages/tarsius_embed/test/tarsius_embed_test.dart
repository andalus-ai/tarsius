import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_embed/tarsius_embed.dart';

void main() {
  test('uses safe host defaults for an embedded dashboard', () {
    const config = TarsiusEmbedConfig(
      scope: TarsiusScope(
        organizationId: 'org-a',
        applicationId: 'app-a',
        environmentId: 'production',
      ),
    );

    expect(config.refreshInterval, const Duration(seconds: 30));
    expect(config.queryClient, isNull);
    expect(config.extensions, isEmpty);
    expect(config.dashboards, isNull);
  });
}
