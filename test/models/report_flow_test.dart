import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/report_flow.dart';

void main() {
  group('ReportFlowResult.fromJson', () {
    test('parses nodes and links, links referring to nodes by id', () {
      final json = {
        'currency': 'USD',
        'incomplete': false,
        'nodes': [
          {
            'id': 'income:income',
            'name': 'Income',
            'color': null,
            'icon': null,
            'kind': 'income',
            'total': 3000.0,
          },
          {
            'id': 'hub:income',
            'name': 'Income',
            'color': null,
            'icon': null,
            'kind': 'hub',
            'total': 3000.0,
          },
          {
            'id': 'category:housing',
            'name': 'Housing',
            'color': '#0000FF',
            'icon': 'home',
            'kind': 'category',
            'total': 1000.0,
          },
        ],
        'links': [
          {'source': 'income:income', 'target': 'hub:income', 'amount': 3000.0},
          {
            'source': 'hub:income',
            'target': 'category:housing',
            'amount': 1000.0,
          },
        ],
      };

      final flow = ReportFlowResult.fromJson(json);

      expect(flow.nodes, hasLength(3));
      expect(flow.links, hasLength(2));
      expect(flow.nodes.map((n) => n.id), contains('hub:income'));
      expect(flow.links.first.source, 'income:income');
      expect(flow.links.first.target, 'hub:income');
    });
  });
}
