/// Employee help desk contracts, separate from the store-customer inbox.
class EmployeeSupportRoutes {
  static bool allows(String method, String path) =>
      RegExp(r'^GET platform-employee-support/conversations(?:/[1-9][0-9]{0,17}|/unread-count)?$')
          .hasMatch('$method $path') ||
      RegExp(r'^(?:POST platform-employee-support/conversations(?:/[1-9][0-9]{0,17}/(?:messages|read|typing|presence)|/[1-9][0-9]{0,17}/messages/[1-9][0-9]{0,17}/reaction)?|PUT platform-employee-support/conversations/[1-9][0-9]{0,17}/status)$')
          .hasMatch('$method $path');
}
