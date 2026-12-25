/// The pages that a link in an email opens: a new password, a new email address.
library;

import 'package:material_ui/material_ui.dart';

import 'session.dart';
import 'widgets.dart';

/// From the link in the email about a forgotten password.
class ResetPage extends StatelessWidget {
  const ResetPage(this.token, {super.key});
  final String token;

  @override
  Widget build(BuildContext context) =>
      Fill.page('Choose a new password', [line('newPassword', 'New password, 8 or more characters', secret: true)], 'Save', (v) async {
        await context.session.api.call('POST', '/v1/password-resets/use', body: {'token': token, ...v});
        if (context.mounted) say(context, 'Password changed. You can sign in with it now.');
      });
}

/// From the link sent to a new email address.
class ConfirmPage extends StatelessWidget {
  const ConfirmPage(this.token, {super.key});
  final String token;

  @override
  Widget build(BuildContext context) => Fill.page('Confirm your new email', const [], 'Confirm', (_) async {
    await context.session.api.call('POST', '/v1/email-changes/use', body: {'token': token});
    if (context.mounted) say(context, 'Your email has changed.');
  }, about: 'Your account then uses the address that this link was sent to.');
}
