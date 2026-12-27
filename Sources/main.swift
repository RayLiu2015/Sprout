import AppKit

if CommandLine.arguments.dropFirst().first == "cli" {
    exit(runReader(Array(CommandLine.arguments.dropFirst(2))))
}
MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.regular)
    let delegate = SproutApp()
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
}
