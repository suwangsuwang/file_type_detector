//
//  ContentView.swift
//  test- judge-file-type
//
//  Created by wang su on 2025/8/22.
//

import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct ContentView: View {
    @State private var isDragging = false
    @State private var currentDragResult: FileDetectionResult?
    @State private var debugMessage = "等待拖拽文件..."
    @State private var showPermissionAlert = false
    @State private var globalMonitor: Any?
    @State private var localMonitor: Any?
    @State private var pasteboardTimer: Timer?
    @State private var dragStartTime: Date?
    @State private var lastPasteboardChangeCount = 0
    @State private var detectionResults: [FileDetectionResult] = []
    
    // 统一的透明拖拽检测窗口管理
    @State private var dragDetectionWindow: NSWindow?
    @State private var isDragDetectionActive = false
    @State private var lastMouseLocation: NSPoint = .zero
    
    var body: some View {
        VStack(spacing: 20) {
            Text("文件类型检测器")
                .font(.title)
                .fontWeight(.bold)
            
            Text(debugMessage)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
            
            if let result = currentDragResult {
                VStack(alignment: .leading, spacing: 12) {
                    Text("当前检测结果:")
                        .font(.headline)
                        .fontWeight(.bold)
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("文件名:")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text(result.fileName)
                                .font(.body)
                                .fontWeight(.medium)
                        }
                        Spacer()
                    }
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("类型:")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text(result.description)
                                .font(.body)
                                .foregroundColor(result.isFileType ? .green : .orange)
                                .fontWeight(.medium)
                        }
                        Spacer()
                    }
                    
                    HStack {
                        Image(systemName: result.isFileType ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(result.isFileType ? .green : .orange)
                        Text(result.isFileType ? "这是一个文件" : "这不是文件")
                            .font(.caption)
                            .foregroundColor(result.isFileType ? .green : .orange)
                        Spacer()
                    }
                }
                .padding()
                .background(Color.blue.opacity(0.1))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                )
            }
            
            if !detectionResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("检测历史:")
                        .font(.headline)
                    
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(detectionResults.prefix(10), id: \.fileName) { result in
                                HStack {
                                    Text(result.fileName)
                                        .font(.caption)
                                    Spacer()
                                    Text(result.description)
                                        .font(.caption)
                                        .foregroundColor(result.isFileType ? .green : .orange)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.gray.opacity(0.05))
                                .cornerRadius(4)
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(8)
            }
            
            Button("授予辅助功能权限") {
                showPermissionAlert = true
            }
            .buttonStyle(.borderedProminent)
            .alert("需要辅助功能权限", isPresented: $showPermissionAlert) {
                Button("打开系统偏好设置") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Button("取消", role: .cancel) { }
            } message: {
                Text("请在系统偏好设置 > 安全性与隐私 > 隐私 > 辅助功能中允许此应用访问。")
            }
            
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            print("ContentView onAppear 被调用")
            setupGlobalDragListener()
            // 初始化统一的透明视图
            initializeUnifiedTransparentView()
        }
        .onDisappear {
            print("ContentView onDisappear 被调用")
            cleanupMonitors()
            cleanupUnifiedTransparentView()
        }
    }
    
    // MARK: - 统一的透明视图管理
    
    private func initializeUnifiedTransparentView() {
        print("初始化统一的透明视图")
        
        // 创建全屏幕透明窗口
        let screenFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let window = NSWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        
        // 设置窗口属性
        window.backgroundColor = NSColor.clear
        window.isOpaque = false
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        
        // 创建透明视图
        let transparentView = UnifiedTransparentDragDetectionView { fileURL in
            print("统一透明视图检测到文件: \(fileURL)")
            self.processFileURL(fileURL)
        }
        
        window.contentView = transparentView
        
        // 初始状态：缩小为1px × 1px并隐藏
        let minimizedFrame = NSRect(x: 0, y: 0, width: 1, height: 1)
        window.setFrame(minimizedFrame, display: false)
        window.orderBack(nil)
        
        // 保存窗口引用
        dragDetectionWindow = window
        isDragDetectionActive = false
        
        print("统一透明视图初始化完成")
    }
    
    private func expandTransparentViewToFullScreen() {
        guard let window = dragDetectionWindow, !isDragDetectionActive else { return }
        
        print("展开透明视图到全屏幕")
        
        // 获取屏幕尺寸
        let screenFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
        
        // 展开到全屏幕
        window.setFrame(screenFrame, display: true)
        window.orderFront(nil)
        
        // 重置检测状态
        if let transparentView = window.contentView as? UnifiedTransparentDragDetectionView {
            transparentView.resetDetectionState()
        }
        
        isDragDetectionActive = true
        debugMessage = "透明检测视图已展开，请拖拽文件"
    }
    
    private func minimizeTransparentView() {
        guard let window = dragDetectionWindow, isDragDetectionActive else { return }
        
        print("缩小透明视图为1px × 1px")
        
        // 缩小为1px × 1px
        let minimizedFrame = NSRect(x: 0, y: 0, width: 1, height: 1)
        window.setFrame(minimizedFrame, display: false)
        window.orderBack(nil)
        
        isDragDetectionActive = false
        debugMessage = "透明检测视图已缩小"
    }
    
    private func cleanupUnifiedTransparentView() {
        print("清理统一透明视图")
        if let window = dragDetectionWindow {
            window.close()
            dragDetectionWindow = nil
        }
        isDragDetectionActive = false
    }
    
    private func setupGlobalDragListener() {
        print("setupGlobalDragListener 被调用")
        
        // 检查权限
        let hasPermission = AXIsProcessTrusted()
        print("权限检查结果: \(hasPermission)")
        
        if hasPermission {
            print("权限已获取，开始设置监听器")
            debugMessage = "权限已获取，正在设置监听器..."
            
            // 设置全局事件监听器
            if globalMonitor == nil {
                globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .otherMouseDown, .otherMouseUp]) { event in
                    handleGlobalDrag(event: event)
                }
            }
            
            print("监听器设置完成")
            debugMessage = "监听器设置完成，请开始拖拽文件"
        } else {
            print("权限被拒绝")
            debugMessage = "需要辅助功能权限来监听全局拖拽事件"
            showPermissionAlert = true
        }
    }
    
    private func handleGlobalDrag(event: NSEvent) {
        print("全局事件被触发: \(event.type.rawValue)")
        
        switch event.type {
        case .leftMouseDown:
            print("鼠标按下，开始拖拽")
            dragStartTime = Date()
            isDragging = true
            lastMouseLocation = NSEvent.mouseLocation
            debugMessage = "检测到拖拽开始"
            
            // 展开透明视图到全屏幕
            DispatchQueue.main.async {
                self.expandTransparentViewToFullScreen()
            }
            
        case .leftMouseDragged:
            print("检测到拖拽事件")
            lastMouseLocation = NSEvent.mouseLocation
            
        case .leftMouseUp:
            print("鼠标释放，停止拖拽")
            isDragging = false
            dragStartTime = nil
            debugMessage = "拖拽结束"
            
            // 缩小透明视图为1px × 1px
            DispatchQueue.main.async {
                self.minimizeTransparentView()
            }
            
        default:
            break
        }
    }
    
    private func processFileURL(_ url: URL) {
        let fileName = url.lastPathComponent
        let path = url.path
        
        print("处理文件: \(fileName), 路径: \(path)")
        debugMessage = "检测到文件: \(fileName)"
        
        let result = detectFileType(fileName: fileName, path: path)
        currentDragResult = result
        
        // 添加到历史记录
        if !detectionResults.contains(where: { $0.fileName == fileName }) {
            detectionResults.insert(result, at: 0)
        }
        
        print("文件类型检测结果: \(result.description)")
        
        // 更新界面显示并缩小透明视图
        DispatchQueue.main.async {
            self.debugMessage = "检测完成: \(fileName) - \(result.description)"
            // 确认获取到文件类型后，缩小透明视图
            self.minimizeTransparentView()
        }
    }
    
    private func detectFileType(fileName: String, path: String) -> FileDetectionResult {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        
        // 检查文件是否存在
        guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else {
            return FileDetectionResult(
                fileName: fileName,
                description: "❌ 文件不存在",
                isFileType: false
            )
        }
        
        // 优先根据后缀判断应用程序
        if path.hasSuffix(".app") || path.hasSuffix(".bundle") {
            return FileDetectionResult(
                fileName: fileName,
                description: "🚀 应用程序",
                isFileType: false
            )
        }
        
        // 如果是目录，则判定为文件夹
        if isDirectory.boolValue {
            return FileDetectionResult(
                fileName: fileName,
                description: "📁 文件夹",
                isFileType: false
            )
        }
        
        // 获取文件扩展名
        let fileExtension = (fileName as NSString).pathExtension.lowercased()
        // 根据扩展名判断文件类型
        let fileTypeDescription = getFileTypeDescription(for: fileExtension)
        
        return FileDetectionResult(
            fileName: fileName,
            description: "📄 文件（\(fileTypeDescription)）",
            isFileType: true
        )
    }
    
    private func getFileTypeDescription(for extension: String) -> String {
        switch `extension` {
        case "jpg", "jpeg", "png", "gif", "bmp", "tiff", "webp", "svg", "ico":
            return "🖼️ 图片文件"
        case "mp4", "avi", "mov", "wmv", "flv", "mkv", "webm", "m4v", "3gp":
            return "🎬 视频文件"
        case "mp3", "wav", "aac", "flac", "ogg", "m4a", "wma", "aiff":
            return "🎵 音频文件"
        case "pdf":
            return "📄 PDF文档"
        case "doc", "docx":
            return "📝 Word文档"
        case "xls", "xlsx":
            return "📊 Excel表格"
        case "ppt", "pptx":
            return "📈 PowerPoint演示文稿"
        case "txt", "rtf", "md":
            return "📄 文本文件"
        case "zip", "rar", "7z", "tar", "gz", "bz2":
            return "📦 压缩文件"
        case "html", "htm", "css", "js", "php", "py", "java", "swift", "c", "cpp", "h", "cs", "rb", "go", "rs":
            return "💻 代码文件"
        case "json", "xml", "csv", "yaml", "yml":
            return "📋 数据文件"
        case "plist":
            return "⚙️ 配置文件"
        case "db", "sqlite", "sql":
            return "🗄️ 数据库文件"
        case "exe", "pkg", "deb", "rpm":
            return "⚙️ 安装包文件"
        case "psd", "ai", "sketch", "fig":
            return "🎨 设计文件"
        case "pages", "numbers", "keynote":
            return "📱 iWork文档"
        case "epub", "mobi", "azw3":
            return "📚 电子书文件"
        case "dmg", "iso", "img":
            return "💿 镜像文件"
        case "ipa":
            return "📱 iOS应用包"
        case "log":
            return "📋 日志文件"
        case "bak", "backup":
            return "💾 备份文件"
        case "tmp", "temp":
            return "🗑️ 临时文件"
        default:
            if `extension`.isEmpty {
                return "📄 无扩展名文件"
            } else {
                return "❓ 未知文件类型 (.\(`extension`))"
            }
        }
    }
    
    private func cleanupMonitors() {
        if let globalMonitor = globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        if let localMonitor = localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        if let timer = pasteboardTimer {
            timer.invalidate()
        }
    }
}

// MARK: - 统一的透明拖拽检测视图

class UnifiedTransparentDragDetectionView: NSView {
    private let onFileDetected: (URL) -> Void
    private var hasDetectedFile: Bool = false
    
    init(onFileDetected: @escaping (URL) -> Void) {
        self.onFileDetected = onFileDetected
        super.init(frame: .zero)
        
        // 注册拖拽类型
        registerForDraggedTypes([
            .fileURL,
            NSPasteboard.PasteboardType("public.file-url"),
            NSPasteboard.PasteboardType("public.url"),
            NSPasteboard.PasteboardType("NSFilenamesPboardType"),
            NSPasteboard.PasteboardType("NSFilesPromisePboardType")
        ])
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        print("统一透明视图接收到拖拽进入")
        // 尝试早期获取文件信息
        tryFileDetection(from: sender)
        return .copy
    }
    
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        print("统一透明视图执行拖拽操作")
        
        // 如果已经检测到文件，直接返回
        if hasDetectedFile {
            return true
        }
        
        // 否则尝试在拖拽操作时获取
        return tryFileDetection(from: sender)
    }
    
    override func draggingExited(_ sender: NSDraggingInfo?) {
        print("统一透明视图接收到拖拽退出")
    }
    
    // 文件检测方法
    private func tryFileDetection(from sender: NSDraggingInfo) -> Bool {
        // 如果已经检测到文件，避免重复处理
        if hasDetectedFile {
            return true
        }
        
        let pasteboard = sender.draggingPasteboard
        
        // 尝试获取文件URL
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
           let firstURL = urls.first {
            print("检测到文件: \(firstURL.lastPathComponent)")
            hasDetectedFile = true
            onFileDetected(firstURL)
            return true
        }
        
        // 尝试从文件类型获取
        if let data = pasteboard.data(forType: .fileURL),
           let urlString = String(data: data, encoding: .utf8),
           let url = URL(string: urlString) {
            print("检测到文件: \(url.lastPathComponent)")
            hasDetectedFile = true
            onFileDetected(url)
            return true
        }
        
        // 尝试从文件名获取
        if let filenames = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String],
           let firstFilename = filenames.first {
            let url = URL(fileURLWithPath: firstFilename)
            print("检测到文件: \(url.lastPathComponent)")
            hasDetectedFile = true
            onFileDetected(url)
            return true
        }
        
        return false
    }
    
    // 重置检测状态
    func resetDetectionState() {
        hasDetectedFile = false
    }
}

struct FileDetectionResult {
    let fileName: String
    let description: String
    let isFileType: Bool
}
