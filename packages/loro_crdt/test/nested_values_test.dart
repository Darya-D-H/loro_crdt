import 'package:test/test.dart';

import 'helpers.dart';

/// How many lists or maps [v] has inside each other. Ends at null or a value.
int depth(Object? v) => switch (v) {
  [final x] => 1 + depth(x),
  {'k': final x} => 1 + depth(x),
  _ => 0,
};

void main() {
  setUpLoro();

  // Without a limit, a peer can send a value that overflows the stack, which
  // ends the process and can't be caught.
  for (final (name, wrap) in <(String, Object Function(Object))>[
    ('lists', (v) => [v]),
    ('maps', (v) => {'k': v}),
  ]) {
    test('nested $name are cut at 128 levels, and the rest is readable', () {
      Object nested(int levels) {
        Object v = 1;
        for (var i = 0; i < levels; i++) {
          v = wrap(v);
        }
        return v;
      }

      final (a, b) = twoPeers();
      a.getMap('m')
        ..set('allowed', nested(128))
        ..set('deep', nested(200))
        ..set('good', 'kept');
      a.commit();
      sync(a, b);

      final m = b.getMap('m');
      expect(depth(m.get('allowed')), 128);
      expect(depth(m.get('deep')), 128);
      expect(m.get('good'), 'kept');
      // The map itself is one level here.
      final all = m.toJson();
      expect(depth(all['deep']), 127);
      expect(all['good'], 'kept');
    });
  }
}
