#if canImport(SwiftUI)
import SwiftUI
import UIKit
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif

/// Mantiene vivas las descargas cuando minimizas la app.
///
/// - **iOS 26 o superior:** pide al sistema una *tarea continuada*
///   (`BGContinuedProcessingTask`). El propio iOS muestra su barra de progreso y deja
///   que la app siga trabajando en segundo plano. Hay que pedirla desde una acción
///   tuya en primer plano (por eso se llama al pulsar «Descargar»).
/// - **Respaldo:** si eso no está disponible o el sistema lo rechaza, se usa el tiempo
///   extra que iOS da al minimizar la app (unos 30 segundos).
///
/// Los capítulos se bajan con el mismo código de siempre: esto solo evita que iOS
/// suspenda la app mientras hay trabajo.
@MainActor
final class BackgroundDownloads: ObservableObject {
    static let shared = BackgroundDownloads()

    /// Texto para mostrar en la pestaña Descargas (útil para saber qué modo se está usando).
    @Published private(set) var status = "sin trabajo pendiente"

    /// Debe empezar por el bundle ID y estar en `BGTaskSchedulerPermittedIdentifiers`
    /// (archivo `MangaReader-Info.plist`).
    static var taskIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "com.example.MangaReader") + ".download"
    }

    private var registered = false
    /// Hay descargas que todavía necesitan que la app siga viva.
    private var wantsRunning = false
    /// Ya se envió una petición al sistema y aún no empezó.
    private var requestPending = false
    private var lastFraction = 0.0
    private var lastSubtitle = ""
    /// `BGContinuedProcessingTask` en curso (guardado como `AnyObject` para no exigir iOS 26).
    private var activeTask: AnyObject?
    private var graceTask: UIBackgroundTaskIdentifier = .invalid

    // MARK: - Registro

    /// Hay que llamarlo una vez al arrancar la app (en `MangaReaderApp.init`).
    func register() {
        #if compiler(>=6.2)
        guard !registered else { return }
        // Registrar un identificador que no está en el Info.plist hace que iOS cierre la app,
        // así que antes se comprueba. Si falta, se queda el modo limitado.
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        guard permitted.contains(Self.taskIdentifier) else {
            status = "modo limitado (~30 s): falta registrar \(Self.taskIdentifier) en el Info.plist"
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

    // MARK: - Ciclo de vida de una tanda

    /// Hay descargas nuevas. Pide tiempo de segundo plano al sistema si no lo había pedido ya.
    func begin(subtitle: String) {
        wantsRunning = true
        lastSubtitle = subtitle
        guard activeTask == nil, !requestPending else { return }

        #if compiler(>=6.2)
        if #available(iOS 26.0, *), registered {
            let request = BGContinuedProcessingTaskRequest(
                identifier: Self.taskIdentifier,
                title: "Descargando capítulos",
                subtitle: subtitle
            )
            request.strategy = .queue
            do {
                try BGTaskScheduler.shared.submit(request)
                requestPending = true
                status = "esperando al sistema (iOS 26)"
                return
            } catch {
                status = "modo limitado (~30 s): \(error.localizedDescription)"
                return
            }
        }
        #endif
        status = "modo limitado (~30 s)"
    }

    /// Progreso global de la tanda (0...1).
    func update(fraction: Double, remaining: Int) {
        lastFraction = fraction
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = activeTask as? BGContinuedProcessingTask {
            task.progress.completedUnitCount = Int64(fraction * Double(Self.progressUnits))
            let noun = remaining == 1 ? "capítulo" : "capítulos"
            task.updateTitle("Descargando capítulos", subtitle: "Quedan \(remaining) \(noun) · \(lastSubtitle)")
        }
        #endif
    }

    /// Ya no queda nada por descargar.
    func finish() {
        wantsRunning = false
        completeActiveTask(success: true)
        endGrace()
        if !requestPending {
            status = "sin trabajo pendiente"
        }
    }

    // MARK: - Tarea continuada (iOS 26)

    private static let progressUnits = 1000

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func attach(_ task: BGContinuedProcessingTask) {
        requestPending = false
        guard wantsRunning else {
            // Las descargas terminaron antes de que el sistema arrancara la tarea.
            task.setTaskCompleted(success: true)
            status = "sin trabajo pendiente"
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
        status = "sistema (iOS 26)"
    }

    @available(iOS 26.0, *)
    private func taskExpired() {
        status = "el sistema cortó la tarea; sigue en modo limitado"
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

    // MARK: - Respaldo: unos segundos extra al minimizar

    func appMovedToBackground(hasWork: Bool) {
        guard hasWork, graceTask == .invalid else { return }
        graceTask = UIApplication.shared.beginBackgroundTask(withName: "Descargas") {
            // iOS exige terminar la tarea aquí mismo, sin esperar.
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
