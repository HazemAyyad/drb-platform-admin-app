class SocialOperationRoutes {
  static bool isWrite(String method, String path) =>
      method == 'POST' && allows(method, path);
  static bool allows(String method, String path) =>
      RegExp(r'^GET social/(?:dashboard|products|link-preview|conversations|conversations/(?:facebook|instagram)/[1-9][0-9]{0,17})$')
          .hasMatch('$method $path') ||
      RegExp(r'^POST social/conversations/(?:facebook|instagram)/[1-9][0-9]{0,17}/(?:send|send-media|send-products|assign|tags|messages/[1-9][0-9]{0,17}/(?:resend|action|forward))$')
          .hasMatch('$method $path');
}
