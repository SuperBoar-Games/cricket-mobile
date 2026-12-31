import AVFoundation
import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Plays the short sounds, keeps the screen on during an auction, and lets the player choose a picture.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PHPickerViewControllerDelegate {
  private var sounds: [String: AVAudioPlayer] = [:]
  private var commentary: AVAudioPlayer?
  private var commentaryLevel: Float = 1
  private var ambienceLevel: Float = 1
  private let matchSounds: Set<String> = ["toss", "pitch", "bat1", "bat2", "bat3", "gloves", "four", "six", "wicket", "wicketAgainst", "win", "loss"]
  private let auctionSpeech = AVSpeechSynthesizer()
  private var seaWanted = false
  private var picked: FlutterResult?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "phone") else { return }
    FlutterMethodChannel(name: "cricket/phone", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "play": self?.play(call.arguments as! String, registrar)
        case "voiceDirectory": result(self?.voiceDirectory()?.path); return
        case "playCommentary": result(self?.playCommentary(call.arguments as! String)); return
        case "stopCommentary": self?.stopCommentary()
        case "commentaryLevels":
          if let levels = call.arguments as? [String: NSNumber] {
            self?.commentaryLevel = min(1, max(0, levels["voice"]?.floatValue ?? 1))
            self?.ambienceLevel = min(1, max(0, levels["ambience"]?.floatValue ?? 1))
            if let self { commentary?.volume = commentaryLevel }
          }
        case "auctionSpeech":
          if let call = call.arguments as? [String: Any], let text = call["text"] as? String {
            self?.auctionSay(text, after: call["after"] as? Bool == true)
          }
        case "stopAuctionSpeech": self?.auctionSpeech.stopSpeaking(at: .immediate)
        case "auctionVoiceBusy": result(self?.auctionSpeech.isSpeaking ?? false); return
        case "auctionReaction":
          guard let self = self, !self.auctionSpeech.isSpeaking,
                let args = call.arguments as? [String: Any], let text = args["text"] as? String,
                !text.isEmpty, (AVSpeechSynthesisVoice(language: "en-IN") ?? AVSpeechSynthesisVoice(language: "en-US")) != nil
          else { result(false); return }
          self.auctionSay(text, after: true)
          result(true); return
        case "load": (call.arguments as! [String]).forEach { self?.load($0, registrar) }
        case "sea": self?.moveSea(call.arguments as! Bool, registrar)
        case "awake": UIApplication.shared.isIdleTimerDisabled = call.arguments as! Bool
        case "browse": URL(string: call.arguments as! String).map { UIApplication.shared.open($0) }
        case "share": result(Self.share(call.arguments as! String, registrar)); return
        case "picture": self?.pick(result, registrar); return
        case "timezone": result(TimeZone.current.identifier); return
        case "about": result(Self.about()); return
        default: break
        }
        result(nil)
      }
  }

  private func voiceDirectory() -> URL? {
    guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
    var folder = support.appendingPathComponent("voices", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try folder.setResourceValues(values)
      return folder
    } catch {
      return nil
    }
  }

  private func playCommentary(_ name: String) -> Int? {
    stopCommentary()
    guard name.range(of: #"^([a-z]+-[a-zA-Z]+-[a-f0-9]{16}\.m4a|Gullyverse_[A-Za-z0-9_]+\.mp3|A(?:00[1-9]|0[1-9][0-9]|100)\.wav)$"#, options: .regularExpression) != nil,
          let directory = voiceDirectory(),
          let player = try? AVAudioPlayer(contentsOf: directory.appendingPathComponent(name)) else { return nil }
    try? AVAudioSession.sharedInstance().setCategory(.ambient)
    player.volume = commentaryLevel
    guard player.play() else { return nil }
    commentary = player
    return Int(player.duration * 1000)
  }

  private func stopCommentary() {
    commentary?.stop()
    commentary = nil
  }

  private func auctionSay(_ text: String, after: Bool) {
    guard let voice = AVSpeechSynthesisVoice(language: "en-IN") ?? AVSpeechSynthesisVoice(language: "en-US") else { return }
    try? AVAudioSession.sharedInstance().setCategory(.ambient)
    if !after { auctionSpeech.stopSpeaking(at: .immediate) }
    let call = AVSpeechUtterance(string: text)
    call.voice = voice
    auctionSpeech.speak(call)
  }

  private static func about() -> [String] {
    let app = ["CFBundleShortVersionString", "CFBundleVersion"].map { Bundle.main.object(forInfoDictionaryKey: $0) as? String ?? "?" }
    let phone = UIDevice.current
    return ["\(app[0]) (\(app[1]))", "\(phone.model), \(phone.systemName) \(phone.systemVersion)"]
  }

  private static func share(_ link: String, _ registrar: FlutterPluginRegistrar) -> Bool {
    guard let page = registrar.viewController, let url = URL(string: link) else { return false }
    let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    // An iPad shows it as a bubble, which has to point at something
    sheet.popoverPresentationController?.sourceView = page.view
    sheet.popoverPresentationController?.sourceRect = CGRect(x: page.view.bounds.maxX - 96, y: 88, width: 1, height: 1)
    page.present(sheet, animated: true)
    return true
  }

  private func pick(_ result: @escaping FlutterResult, _ registrar: FlutterPluginRegistrar) {
    guard let page = registrar.viewController else { return result(nil) }
    picked?(nil)
    picked = result
    var wanted = PHPickerConfiguration()
    wanted.filter = .images
    let chooser = PHPickerViewController(configuration: wanted)
    chooser.delegate = self
    chooser.isModalInPresentation = true
    page.present(chooser, animated: true)
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    let result = picked
    picked = nil
    guard let item = results.first?.itemProvider else { result?(nil); return }
    _ = item.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
      DispatchQueue.main.async { result?(data.map { FlutterStandardTypedData(bytes: $0) }) }
    }
  }

  @discardableResult
  private func load(_ name: String, _ registrar: FlutterPluginRegistrar) -> AVAudioPlayer? {
    if let player = sounds[name] { return player }
    if sounds.isEmpty {
      // Heard beside the person's own music, and silent when the phone is.
      try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }
    let urls = ["m4a", "wav"].lazy.compactMap {
      Bundle.main.url(forResource: registrar.lookupKey(forAsset: "assets/sounds/\(name).\($0)"), withExtension: nil)
    }
    guard let url = urls.first, let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
    player.prepareToPlay()
    sounds[name] = player
    return player
  }

  private func play(_ name: String, _ registrar: FlutterPluginRegistrar) {
    guard let player = load(name, registrar) else { return }
    if matchSounds.contains(name) {
      player.volume = ambienceLevel * (commentary?.isPlaying == true ? 0.3 : 1)
    }
    player.currentTime = 0
    player.play()
  }

  /// Brings the waves in or takes them away, softly. They keep their place meanwhile.
  private func moveSea(_ on: Bool, _ registrar: FlutterPluginRegistrar) {
    seaWanted = on
    guard let sea = load("home", registrar) else { return }
    if on && !sea.isPlaying {
      sea.numberOfLoops = -1
      sea.volume = 0
      sea.play()
    }
    sea.setVolume(on ? 1 : 0, fadeDuration: on ? 1.5 : 0.25)
    if !on {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
        if self?.seaWanted == false { sea.pause() }
      }
    }
  }
}
