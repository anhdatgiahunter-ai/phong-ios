import SwiftUI
import WebKit
import Photos
import Vision
import UIKit
import CoreImage

struct ContentView: View {
    var body: some View {
        ZStack {
            Color.black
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
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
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

        // Apple Vision 76-Point Face Landmark Detection (A15+ Neural Engine, ~20ms, full geometry for Makeup & Liquify!)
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
                request.constellation = .constellation76Points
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
                    func toCanvas(_ pt: CGPoint) -> [Double] {
                        let x = Double(box.origin.x + pt.x * box.width)
                        let y = Double(1.0 - (box.origin.y + pt.y * box.height))
                        return [x, y]
                    }
                    func mapPoints(_ region: VNFaceLandmarkRegion2D?) -> [[Double]]? {
                        guard let pts = region?.normalizedPoints, !pts.isEmpty else { return nil }
                        return pts.map(toCanvas)
                    }
                    func avg(_ pts: [[Double]]) -> [Double] {
                        var sx = 0.0, sy = 0.0
                        for p in pts { sx += p[0]; sy += p[1] }
                        let n = Double(max(1, pts.count))
                        return [sx / n, sy / n]
                    }
                    func upperArc(_ pts: [[Double]]) -> [[Double]] {
                        guard pts.count >= 4 else { return pts }
                        let c = avg(pts)
                        let upper = pts.filter { $0[1] <= c[1] + 0.004 }
                        return (upper.count >= 3 ? upper : pts).sorted { $0[0] < $1[0] }
                    }

                    let fx = Double(box.midX)
                    let fy = Double(1.0 - box.midY)
                    let fr = Double(max(box.width, box.height)) * 0.54
                    let roll = face.roll?.doubleValue ?? 0.0

                    var payload: [String: Any] = [
                        "source": "apple-vision",
                        "faceX": fx,
                        "faceY": fy,
                        "faceR": fr,
                        "roll": -roll
                    ]

                    if let lm = face.landmarks {
                        if let pts = mapPoints(lm.outerLips) { payload["outerLips"] = pts }
                        if let pts = mapPoints(lm.innerLips) { payload["innerLips"] = pts }
                        if let pts = mapPoints(lm.leftEyebrow) { payload["leftEyebrow"] = pts.sorted { $0[0] < $1[0] } }
                        if let pts = mapPoints(lm.rightEyebrow) { payload["rightEyebrow"] = pts.sorted { $0[0] < $1[0] } }

                        var leftEyeC: [Double]?
                        var rightEyeC: [Double]?
                        if let pts = mapPoints(lm.leftEye) {
                            payload["leftUpperLid"] = upperArc(pts)
                            leftEyeC = avg(pts)
                            payload["leftEyeCenter"] = leftEyeC!
                            if let minX = pts.map({ $0[0] }).min(), let maxX = pts.map({ $0[0] }).max() {
                                payload["eyeWidth"] = maxX - minX
                            }
                        }
                        if let pts = mapPoints(lm.rightEye) {
                            payload["rightUpperLid"] = upperArc(pts)
                            rightEyeC = avg(pts)
                            payload["rightEyeCenter"] = rightEyeC!
                        }

                        var noseC: [Double]?
                        if let pts = mapPoints(lm.nose), pts.count >= 3 {
                            let sortedX = pts.sorted { $0[0] < $1[0] }
                            payload["noseLeft"] = sortedX.first!
                            payload["noseRight"] = sortedX.last!
                            noseC = avg(pts)
                            payload["noseCenter"] = noseC!
                        }

                        if let contour = mapPoints(lm.faceContour), contour.count >= 7 {
                            let n = contour.count
                            payload["faceContour"] = contour
                            payload["templeLeft"] = contour[0]
                            payload["templeRight"] = contour[n - 1]
                            payload["jawLeft"] = contour[max(1, Int(Double(n) * 0.18))]
                            payload["jawLeftMid"] = contour[max(2, Int(Double(n) * 0.32))]
                            payload["chin"] = contour[n / 2]
                            payload["jawRightMid"] = contour[min(n - 3, Int(Double(n) * 0.68))]
                            payload["jawRight"] = contour[min(n - 2, Int(Double(n) * 0.82))]

                            // Accurate cheekbones from eye + nose + jaw geometry
                            if let le = leftEyeC, let re = rightEyeC {
                                let chin = contour[n / 2]
                                let jawL = contour[max(1, Int(Double(n) * 0.22))]
                                let jawR = contour[min(n - 2, Int(Double(n) * 0.78))]
                                payload["leftCheek"] = [le[0] * 0.55 + jawL[0] * 0.45, le[1] * 0.42 + jawL[1] * 0.58]
                                payload["rightCheek"] = [re[0] * 0.55 + jawR[0] * 0.45, re[1] * 0.42 + jawR[1] * 0.58]
                                // Forehead top extrapolated upward along chin -> mid-eye axis
                                let midEye = [(le[0] + re[0]) * 0.5, (le[1] + re[1]) * 0.5]
                                let upX = midEye[0] - chin[0]
                                let upY = midEye[1] - chin[1]
                                payload["foreheadTop"] = [midEye[0] + upX * 0.72, midEye[1] + upY * 0.72]
                            }
                        }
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
            "Access-Control-Allow-Origin": "*",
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
