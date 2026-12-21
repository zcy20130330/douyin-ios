import SwiftUI
import AVFoundation

final class QRScannerController: UIViewController {
    let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let metadataQueue = DispatchQueue(label: "com.qinglan.chat.qr")
    var onCode: ((String) -> Void)?
    var onError: ((String) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configure()
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(for: .video) else {
            onError?("没有可用摄像头")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) { session.addInput(input) }
            let output = AVCaptureMetadataOutput()
            if session.canAddOutput(output) {
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: metadataQueue)
                if output.availableMetadataObjectTypes.contains(.qr) {
                    output.metadataObjectTypes = [.qr]
                }
            }
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            previewLayer = layer
            metadataQueue.async { [weak self] in
                self?.session.startRunning()
            }
        } catch {
            onError?("摄像头启动失败：\(error.localizedDescription)")
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        metadataQueue.async { [weak self] in
            self?.session.stopRunning()
        }
    }
}

extension QRScannerController: AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              obj.type == .qr, let str = obj.stringValue, !str.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onCode?(str)
        }
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void
    var onError: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerController {
        let vc = QRScannerController()
        vc.onCode = onCode
        vc.onError = onError
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {}
}

struct QRScannerScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var scanned: String? = nil
    @State private var camDenied = false
    @State private var errorText: String? = nil
    @State private var tip: String = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let raw = scanned {
                resultView(raw)
            } else if camDenied {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill").font(.system(size: 44)).foregroundStyle(.white)
                    Text("需要相机权限才能扫码").font(.headline).foregroundStyle(.white)
                    Text("请前往系统设置允许访问相机").font(.footnote).foregroundStyle(.white.opacity(0.75))
                    Button("去设置开启") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.brand)
                    Button("关闭") { dismiss() }.foregroundStyle(.white.opacity(0.85))
                }
                .padding(24)
            } else {
                ZStack {
                    QRScannerView(onCode: { code in
                        if scanned == nil {
                            scanned = code
                            tip = ""
                        }
                    }, onError: { msg in
                        errorText = msg
                    })
                    .ignoresSafeArea()

                    // 扫描框与提示：以整屏（含安全区）的几何中心定位，扫描框严格居中
                    GeometryReader { geo in
                        let side: CGFloat = 230
                        let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                        if let err = errorText {
                            Text(err)
                                .foregroundStyle(.white)
                                .padding(12)
                                .qlGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous), interactive: false)
                                .position(center)
                        } else {
                            scanFrame(side: side)
                                .position(center)
                            Text("对准二维码即可自动识别")
                                .font(.footnote)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .qlGlass(in: Capsule(), interactive: false)
                                .position(x: center.x, y: center.y + side / 2 + 34)
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                    VStack {
                        HStack {
                            Button { dismiss() } label: {
                                Image(systemName: "chevron.left")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 42, height: 42)
                                    .contentShape(Circle())
                                    .qlGlass(in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("返回")
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        Spacer()
                    }
                }
            }
        }
        .onAppear { checkCamera() }
    }

    /// 二维码扫描框：iOS 26 原生液态玻璃面板 + 品牌色描边，旧系统回退为半透明材质
    private func scanFrame(side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ZStack {
            Color.clear
                .frame(width: side, height: side)
                .qlGlass(in: shape, interactive: false)
            shape
                .stroke(Theme.brandLight, lineWidth: 3)
                .frame(width: side, height: side)
        }
        .frame(width: side, height: side)
    }

    @ViewBuilder
    private func resultView(_ raw: String) -> some View {
        let info = parseQR(raw)
        VStack(spacing: 16) {
            Image(systemName: "qrcode.viewfinder").font(.system(size: 46)).foregroundStyle(Theme.brandLight)
            Text("扫描结果").font(.title3.weight(.semibold)).foregroundStyle(.white)
            Text(raw)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            VStack(spacing: 10) {
                if let group = info.group {
                    Button {
                        openExternal("mqqapi://card/show_pslcard?src_type=internal&version=1&uin=\(group)&card_type=group") { ok in
                            if !ok { tip = "无法打开 QQ，请确认已安装 QQ" }
                        }
                    } label: {
                        Label("在 QQ 中查看群 \(group)", systemImage: "person.3.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.brand)
                }
                if let qq = info.qq {
                    Button {
                        openExternal("mqqapi://card/show_pslcard?src_type=internal&version=1&uin=\(qq)&card_type=person") { ok in
                            if !ok { tip = "无法打开 QQ，请确认已安装 QQ" }
                        }
                    } label: {
                        Label("在 QQ 中打开用户 \(qq)", systemImage: "person.crop.circle.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered).tint(Theme.brandLight)
                }
                if let link = info.link {
                    Button {
                        UIApplication.shared.open(link)
                    } label: {
                        Label("在浏览器中打开链接", systemImage: "safari")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered).tint(Theme.brandLight)
                }
                Button {
                    UIPasteboard.general.string = raw
                    tip = "已复制"
                } label: {
                    Label("复制二维码内容", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).tint(.gray)
            }
            if !tip.isEmpty { Text(tip).font(.footnote).foregroundStyle(Theme.brandLight) }
            HStack(spacing: 12) {
                Button("继续扫描") {
                    scanned = nil
                    tip = ""
                }
                .buttonStyle(.bordered).tint(.white)
                Button("关闭") { dismiss() }
                    .buttonStyle(.bordered).tint(.white)
            }
            .padding(.top, 6)
        }
        .padding(24)
    }

    private func checkCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            camDenied = false
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if !granted { camDenied = true }
                }
            }
        default:
            camDenied = true
        }
    }
}
