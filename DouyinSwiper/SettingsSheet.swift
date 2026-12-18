import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: FeedStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("baseURL") private var baseURL = "http://192.168.1.54:8788"
    @AppStorage("apiKey") private var apiKey = ""
    @State private var testing = false
    @State private var testResult: String?
    @State private var testOK = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("API 地址", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("API Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("服务端")
                } footer: {
                    Text("例如 http://192.168.1.54:8788 。API Key 在服务器 54 的 /home/zcy/douyin-api/api_key.txt。")
                }

                Section {
                    Button {
                        Task { await saveAndReload() }
                    } label: {
                        Text("保存并加载推荐视频").bold()
                    }
                    Button {
                        Task { await test() }
                    } label: {
                        HStack {
                            if testing { ProgressView() }
                            Text("测试连接")
                        }
                    }
                    if let testResult = testResult {
                        Text(testResult)
                            .font(.footnote)
                            .foregroundStyle(testOK ? .green : .red)
                    }
                } footer: {
                    Text("如果页面提示“请先登录”，说明 54 上的抖音服务还没扫码登录：用浏览器打开 服务地址/login?key=API Key 扫码即可。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func test() async {
        testing = true
        testResult = nil
        defer { testing = false }
        do {
            let health = try await APIClient(baseURL: baseURL, apiKey: apiKey).health()
            testOK = (health.status == "ok")
            testResult = "服务正常 (v\(health.version ?? "?"))，抖音已登录：\(health.logged_in_cookie == true ? "是" : "否")"
        } catch {
            testOK = false
            testResult = error.localizedDescription
        }
    }

    private func saveAndReload() async {
        baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
        store.mode = .recommend
        await store.load()
    }
}