// Phone makers that stop apps in the background (plan Part J: TC3): the steps
// on that maker's own settings, so reminders keep arriving. Null for makers
// that leave apps alone. The wording names menus only, never brands' apps.

String? makerBatterySteps(String? maker) => switch (maker?.toLowerCase()) {
      'vivo' || 'iqoo' => 'Settings → Battery → Background power consumption → Ally → Allow. Also Settings → Apps → Autostart → turn Ally on.',
      'xiaomi' || 'redmi' || 'poco' => 'Settings → Apps → Manage apps → Ally → Autostart on, and Battery saver → No restrictions.',
      'oppo' || 'realme' || 'oneplus' => 'Settings → Battery → More settings → Optimise battery use → Ally → Don’t optimise. Also App info → Allow auto launch.',
      'samsung' => 'Settings → Apps → Ally → Battery → Unrestricted. In Battery → Background usage limits, keep Ally off the sleeping lists.',
      'huawei' || 'honor' => 'Settings → Battery → App launch → Ally → Manage manually, with all three switches on.',
      _ => null,
    };
