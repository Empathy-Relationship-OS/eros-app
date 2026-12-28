package com.eros.eros_app

import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * A fragment activity, with an AppCompat [NormalTheme][R.style.NormalTheme], because Stripe refuses
 * to start without both: card payments then fail (flutter_stripe README, Android setup).
 */
class MainActivity : FlutterFragmentActivity()
