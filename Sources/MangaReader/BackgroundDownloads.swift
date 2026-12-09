#if canImport(SwiftUI)
import SwiftUI
import UIKit
import MangaCore
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif

/// Keeps downloads alive when you leave the app.
///
/// - **iOS 26 or later:** asks the system for a *continued processing task*
///   (`BGContinuedProcessingTask`). iOS shows its own progress bar and lets the app keep
///   working in the background. It must be requested from a foreground action of yours
///   (that's why it's called when you tap "Download").
/// - **Fallback:** if that isn't available or the system refuses, the extra time iOS gives
///   when the app is left (about 30 seconds) is used.
///
/// Chapters download with the usual code: this only keeps iOS from suspending
/// the app while there is work.
@MainActor
final class BackgroundDownloads: ObservableObject {
    static let shared = BackgroundDownloads()

    /// Text shown in the Downloads tab (handy to know which mode is in use).
    @Published private(set) var status = L("nothing pending")

    /// Must start with the bundle ID and be listed in `BGTaskSchedulerPermittedIdentifiers`
    /// (file `MangaReader-Info.plist`).
    static var taskIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "com.example.MangaReader") + ".download"
    }

    private var registered = false
    /// There are downloads that still need the app alive.
    private var wantsRunning = false
    /// A request was already sent to the system and hasn't started yet.
    private var requestPending = false
    private var lastFraction = 0.0
    private var lastSubtitle = ""
    /// Running `BGContinuedProcessingTask` (kept as `AnyObject` so iOS 26 isn't required).
    private var activeTask: AnyObject?
    private var graceTask: UIBackgroundTaskIdentifier = .invalid

    // MARK: - Registration

    /// Must be called once at launch (in `MangaReaderApp.init`).
    func register() {
        #if compiler(>=6.2)
        guard !registered else { return }
        // Registering an identifier missing from the Info.plist makes iOS kill the app,
        // so it is checked first. If it's missing, limited mode stays.
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        guard permitted.contains(Self.taskIdentifier) else {
            status = L("limited mode (~30 s): %@ must be listed in the Info.plist", Self.taskIdentifier)
            return
        }
        if #available(iOS 26.0, *) {
            registered = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: Self.taskIdentifier,
                using: nil
            ) { task in
                guard let task = task as? BGContinuedProcessingTask else { return }
                Task { @MainActor in
                    BackgroundDownloads.shared.attach(task)
                }
            }
        }
        #endif
    }

    // MARK: - Batch life cycle

    /// There are new downloads. Asks the system for background time if not asked yet.
    func begin(subtitle: String) {
        wantsRunning = true
        lastSubtitle = subtitle
        guard activeTask == nil, !requestPending else { return }

        #if compiler(>=6.2)
        if #available(iOS 26.0, *), registered {
            let request = BGContinuedProcessingTaskRequest(
                identifier: Self.taskIdentifier,
                title: L("Downloading chapters"),
                subtitle: subtitle
            )
            request.strategy = .queue
            do {
                try BGTaskScheduler.shared.submit(request)
                requestPending = true
                status = L("waiting for the system (iOS 26)")
                return
            } catch {
                status = L("limited mode (~30 s): %@", error.localizedDescription)
                return
            }
        }
        #endif
        status = L("limited mode (~30 s)")
    }

    /// Overall progress of the batch (0...1).
    func update(fraction: Double, remaining: Int) {
        lastFraction = fraction
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = activeTask as? BGContinuedProcessingTask {
            task.progress.completedUnitCount = Int64(fraction * Double(Self.progressUnits))
            let left = remaining == 1 ? L("1 chapter left") : L("%ld chapters left", remaining)
            task.updateTitle(L("Downloading chapters"), subtitle: "\(left) · \(lastSubtitle)")
        }
        #endif
    }

    /// Nothing left to download.
    func finish() {
        wantsRunning = false
        completeActiveTask(success: true)
        endGrace()
        if !requestPending {
            status = L("nothing pending")
        }
    }

    // MARK: - Continued processing task (iOS 26)

    private static let progressUnits = 1000

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func attach(_ task: BGContinuedProcessingTask) {
        requestPending = false
        guard wantsRunning else {
            // The downloads finished before the system started the task.
            task.setTaskCompleted(success: true)
            status = L("nothing pending")
            return
        }
        activeTask = task
        task.progress.totalUnitCount = Int64(Self.progressUnits)
        task.progress.completedUnitCount = Int64(lastFraction * Double(Self.progressUnits))
        task.expirationHandler = {
            Task { @MainActor in
                BackgroundDownloads.shared.taskExpired()
            }
        }
        status = L("system (iOS 26)")
    }

    @available(iOS 26.0, *)
    private func taskExpired() {
        status = L("the system stopped the task; continuing in limited mode")
        completeActiveTask(success: false)
    }
    #endif

    private func completeActiveTask(success: Bool) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = activeTask as? BGContinuedProcessingTask {
            task.setTaskCompleted(success: success)
        }
        #endif
        activeTask = nil
    }

    // MARK: - Fallback: a few extra seconds after leaving the app

    func appMovedToBackground(hasWork: Bool) {
        guard hasWork, graceTask == .invalid else { return }
        graceTask = UIApplication.shared.beginBackgroundTask(withName: "Downloads") {
            // iOS requires ending the task right here, without waiting.
            MainActor.assumeIsolated {
                BackgroundDownloads.shared.endGrace()
            }
        }
    }

    func appBecameActive() {
        endGrace()
    }

    private func endGrace() {
        guard graceTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(graceTask)
        graceTask = .invalid
    }
}
#endif
