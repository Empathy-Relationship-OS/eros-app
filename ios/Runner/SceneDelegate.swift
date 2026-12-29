import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// Gives the app delegate the window too. With scenes only the scene has it, but the Stripe plugin
  /// still asks the app delegate for the window to show Apple Pay and the bank's approval page on.
  /// Without this, Apple Pay never appears and every card that needs bank approval fails.
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    (UIApplication.shared.delegate as? FlutterAppDelegate)?.window = window
  }
}
