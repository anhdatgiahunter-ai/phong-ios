import SwiftUI
import WebKit
import Photos
import Vision
import UIKit
import CoreImage

struct ContentView: View {
    var body: some View {
        ZStack {
            Color(red: 0.11, green: 0.11, blue: 0.11)
                .ignoresSafeArea()
            PhongWebView()
        }
    }
}

struct PhongWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let schemeHandler = LocalBundleSchemeHandler()
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "phong")

        let userContentController = WKUserContentController()
        userContentController.add(context.coordinator, name: "phongExport")
        userContentController.add(context.coordinator, name: "phongDetectFace")
        userContentController.add(context.coordinator, name: "phongSegmentBg")
        config.userContentController = userContentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.11, green: 0.11, blue: 0.11, alpha: 1.0)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.uiDelegate = context.coordinator
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView

        if let url = URL(string: "phong://app/index.html") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "phongExport" {
                handleExport(message.body)
            } else if message.name == "phongDetectFace" {
                handleDetectFace(message.body)
            } else if message.name == "phongSegmentBg" {
                handleSegmentBackground(message.body)
            }
        }

        private func handleExport(_ body: Any) {
            guard let dict = body as? [String: Any],
                  let base64 = dict["data"] as? String,
                  let filename = dict["filename"] as? String,
                  let data = Data(base64Encoded: base64) else {
                return
            }
            let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
            do {
                try data.write(to: tmpURL)
                DispatchQueue.main.async {
                    guard let rootVC = Self.topViewController() else { return }
                    let activityVC = UIActivityViewController(activityItems: [tmpURL], applicationActivities: nil)
                    if let popover = activityVC.popoverPresentationController {
                        popover.sourceView = rootVC.view
                        popover.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
                    }
                    rootVC.present(activityVC, animated: true)
                }
            } catch {
                print("Phong export error: \(error)")
            }
        }

        // Apple Vision AI Face & Landmark Detection (runs locally on iPhone Neural Engine)
        private func handleDetectFace(_ body: Any) {
            guard let dict = body as? [String: Any],
                  let base64 = dict["data"] as? String,
                  let data = Data(base64Encoded: base64),
                  let uiImage = UIImage(data: data),
                  let cgImage = uiImage.cgImage else {
                sendLandmarksToJS(nil)
                return
            }

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let request = VNDetectFaceLandmarksRequest()
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    guard let face = (request.results as? [VNFaceObservation])?.max(by: {
                        ($0.boundingBox.width * $0.boundingBox.height) < ($1.boundingBox.width * $1.boundingBox.height)
                    }) else {
                        self?.sendLandmarksToJS(nil)
                        return
                    }

                    let box = face.boundingBox
                    // Convert Vision (origin bottom-left) to Canvas (origin top-left)
                    let fx = box.midX
                    let fy = 1.0 - box.midY
                    let fr = max(box.width, box.height) * 0.56

                    func mapPoints(_ region: VNFaceLandmarkRegion2D?) -> [[Double]]? {
                        guard let pts = region?.normalizedPoints, !pts.isEmpty else { return nil }
                        return pts.map { pt in
                            let x = Double(box.origin.x + pt.x * box.width)
                            let y = Double(1.0 - (box.origin.y + pt.y * box.height))
                            return [x, y]
                        }
                    }

                    var payload: [String: Any] = [
                        "source": "apple-vision",
                        "faceX": Double(fx),
                        "faceY": Double(fy),
                        "faceR": Double(fr)
                    ]
                    if let lm = face.landmarks {
                        if let pts = mapPoints(lm.outerLips) { payload["outerLips"] = pts }
                        if let pts = mapPoints(lm.leftEye) { payload["leftEye"] = pts }
                        if let pts = mapPoints(lm.rightEye) { payload["rightEye"] = pts }
                        if let pts = mapPoints(lm.leftEyebrow) { payload["leftEyebrow"] = pts }
                        if let pts = mapPoints(lm.rightEyebrow) { payload["rightEyebrow"] = pts }
                        if let pts = mapPoints(lm.nose) { payload["nose"] = pts }
                    }
                    self?.sendLandmarksToJS(payload)
                } catch {
                    self?.sendLandmarksToJS(nil)
                }
            }
        }

        // Apple Vision AI Background Matting (iOS 17+ Foreground Instance Mask, fallback iOS 15+ Accurate Person Segmentation)
        private func handleSegmentBackground(_ body: Any) {
            guard let dict = body as? [String: Any],
                  let base64 = dict["data"] as? String,
                  let data = Data(base64Encoded: base64),
                  let uiImage = UIImage(data: data),
                  let cgImage = uiImage.cgImage else {
                sendBgMaskToJS(nil)
                return
            }

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let ciContext = CIContext()
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                var maskPixelBuffer: CVPixelBuffer?

                if #available(iOS 17.0, *) {
                    let fgReq = VNGenerateForegroundInstanceMaskRequest()
                    if (try? handler.perform([fgReq])) != nil,
                       let obs = fgReq.results?.first,
                       !obs.allInstances.isEmpty,
                       let buf = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) {
                        maskPixelBuffer = buf
                    }
                }

                if maskPixelBuffer == nil {
                    let personReq = VNGeneratePersonSegmentationRequest()
                    personReq.qualityLevel = .accurate
                    personReq.outputPixelFormat = kCVPixelFormatType_OneComponent8
                    if (try? handler.perform([personReq])) != nil,
                       let obs = personReq.results?.first {
                        maskPixelBuffer = obs.pixelBuffer
                    }
                }

                guard let buf = maskPixelBuffer else {
                    self?.sendBgMaskToJS(nil)
                    return
                }
                let ciImg = CIImage(cvPixelBuffer: buf)
                guard let outCG = ciContext.createCGImage(ciImg, from: ciImg.extent),
                      let pngData = UIImage(cgImage: outCG).pngData() else {
                    self?.sendBgMaskToJS(nil)
                    return
                }
                self?.sendBgMaskToJS(pngData.base64EncodedString())
            }
        }

        private func sendBgMaskToJS(_ base64Png: String?) {
            DispatchQueue.main.async { [weak self] in
                guard let webView = self?.webView else { return }
                if let b64 = base64Png {
                    webView.evaluateJavaScript("window.__phongApplyBgMask && window.__phongApplyBgMask('\(b64)');", completionHandler: nil)
                } else {
                    webView.evaluateJavaScript("window.__phongApplyBgMask && window.__phongApplyBgMask(null);", completionHandler: nil)
                }
            }
        }

        private func sendLandmarksToJS(_ payload: [String: Any]?) {
            DispatchQueue.main.async { [weak self] in
                guard let webView = self?.webView else { return }
                if let payload = payload,
                   let jsonData = try? JSONSerialization.data(withJSONObject: payload),
                   let jsonStr = String(data: jsonData, encoding: .utf8) {
                    webView.evaluateJavaScript("window.__phongApplyLandmarks && window.__phongApplyLandmarks(\(jsonStr));", completionHandler: nil)
                } else {
                    webView.evaluateJavaScript("window.__phongApplyLandmarks && window.__phongApplyLandmarks(null);", completionHandler: nil)
                }
            }
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            guard let vc = Self.topViewController() else { completionHandler(); return }
            let alert = UIAlertController(title: "Phong", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            vc.present(alert, animated: true)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            guard let vc = Self.topViewController() else { completionHandler(false); return }
            let alert = UIAlertController(title: "Phong", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Hủy", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "Đồng ý", style: .default) { _ in completionHandler(true) })
            vc.present(alert, animated: true)
        }

        private static func topViewController() -> UIViewController? {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
                return nil
            }
            var top = root
            while let presented = top.presentedViewController {
                top = presented
            }
            return top
        }
    }
}

final class LocalBundleSchemeHandler: NSObject, WKURLSchemeHandler {
    private let webRoot: URL? = Bundle.main.resourceURL?.appendingPathComponent("WebBundle")

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, let webRoot = webRoot else {
            urlSchemeTask.didFailWithError(NSError(domain: "PhongScheme", code: 404))
            return
        }

        var relPath = url.path
        if relPath.isEmpty || relPath == "/" {
            relPath = "index.html"
        } else if relPath.hasPrefix("/") {
            relPath.removeFirst()
        }

        let fileURL = webRoot.appendingPathComponent(relPath)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/plain"])!
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didFinish()
            return
        }

        let mimeType = Self.mimeType(for: fileURL.pathExtension.lowercased())
        let headers: [String: String] = [
            "Content-Type": mimeType,
            "Content-Length": "\(data.count)",
            "Cache-Control": "no-cache",
            "Cross-Origin-Opener-Policy": "same-origin",
            "Cross-Origin-Embedder-Policy": "require-corp",
            "Cross-Origin-Resource-Policy": "same-origin"
        ]
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private static func mimeType(for ext: String) -> String {
        switch ext {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "wasm": return "application/wasm"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "webmanifest": return "application/manifest+json"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "svg": return "image/svg+xml"
        case "otf": return "font/otf"
        case "ttf": return "font/ttf"
        case "tflite", "task": return "application/octet-stream"
        default: return "application/octet-stream"
        }
    }
}
