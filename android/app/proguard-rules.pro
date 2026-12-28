# Rules for the release build, which shrinks the code. Flutter's Gradle plugin reads this file.

# Stripe's card-to-wallet feature is an optional library this app doesn't include (flutter_stripe
# README, Android setup step 7). Without these the release build stops on its missing classes.
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivity$g
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivityStarter$Args
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivityStarter$Error
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivityStarter
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningEphemeralKeyProvider
