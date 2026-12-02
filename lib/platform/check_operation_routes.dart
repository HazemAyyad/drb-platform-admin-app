/// Explicit incoming/outgoing check operations, scoped to the active shop.
class CheckOperationRoutes {
  static const reads = <String>{
    'GET not-cashed/outgoing/checks',
    'GET partially-paid/outgoing/checks',
    'GET cashed/to/person/outgoing/checks',
    'GET cancelled/outgoing/checks',
    'GET returned/outgoing/checks',
    'GET general/outgoing/checks/data',
    'GET general/checks/data/first/page',
    'GET cashed/outgoing/checks',
    'GET archived/outgoing/checks',
    'GET check-notification-rules',
    'GET check-notification-rules/check-owner',
    'POST show/check',
    'GET not-cashed/incoming/checks',
    'GET cashed/to/person/incoming/checks',
    'GET cancelled/incoming/checks',
    'GET returned/incoming/checks',
    'GET cashed/incoming/checks',
    'GET general/incoming/checks/data',
    'GET cashed/to/box/incoming/checks',
    'GET archived/incoming/checks',
  };
  static const writes = <String>{
    'POST add/outgoing/check',
    'POST add/outgoing/checks/batch',
    'POST cancel/an/outgoing/check',
    'POST return/an/outgoing/check',
    'POST cash/an/outgoing/check',
    'POST cash/an/outgoing/check/to/person',
    'POST edit/outgoing/check',
    'POST delete/outgoing/check',
    'POST cash/outgoing/check/from/box',
    'POST outgoing/checks/partial-settlement',
    'POST outgoing/checks/update-schedule',
    'POST add/incoming/check',
    'POST add/incoming/checks/batch',
    'POST check-notification-rules',
    'PUT check-notification-rules/check-owner-phone',
    'PUT check-notification-rules/{rule}',
    'DELETE check-notification-rules/{rule}',
    'POST cash/incoming/check/to/person',
    'POST cash/incoming/check/to/box',
    'POST cancel/an/incoming/check',
    'POST return/an/incoming/check',
    'POST cash/an/incoming/check',
    'POST edit/incoming/check',
    'POST delete/incoming/check',
  };

  static bool _matches(Set<String> routes, String route) =>
      routes.any((pattern) => RegExp(r'^' +
              RegExp.escape(pattern)
                  .replaceAll(r'\{rule\}', r'[1-9][0-9]{0,17}') +
              r'$')
          .hasMatch(route));
  static bool isRead(String method, String path) =>
      _matches(reads, '$method $path');
  static bool isWrite(String method, String path) =>
      _matches(writes, '$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || isWrite(method, path);
}
