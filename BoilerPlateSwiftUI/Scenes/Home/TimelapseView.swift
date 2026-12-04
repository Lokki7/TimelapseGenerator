//
//  TimelapseView.swift
//  BoilerPlateSwiftUI
//
//  Created for timelapse video generation.
//

import SwiftUI
import AVKit
import Photos
import ImageIO
import PhotosUI

@available(iOS 16.0, *)
struct TimelapseView: View {
    @State private var allAssetIdentifiers: [String] = [] // Все выбранные идентификаторы
    @State private var totalSelectedCount: Int = 0 // Исходное количество выбранных фотографий
    @State private var showGalleryRangePicker = false
    @State private var videoDuration: Double = 5.0
    @State private var videoDurationText: String = "5.0"
    @State private var selectedResolution: VideoResolution = .p1080
    @State private var isGenerating = false
    
    enum VideoResolution: String, CaseIterable {
        case p720 = "720p"
        case p1080 = "1080p"
        case p4K = "4K"
        
        var width: Int {
            switch self {
            case .p720: return 720
            case .p1080: return 1080
            case .p4K: return 2160
            }
        }
        
        var height: Int {
            switch self {
            case .p720: return 1280
            case .p1080: return 1920
            case .p4K: return 3840
            }
        }
    }
    @State private var generationProgress: Double = 0.0
    @State private var generatedVideoURL: URL?
    @State private var showVideoPlayer = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var errorTitle = "Ошибка"
    @State private var showDeleteConfirmation = false
    @State private var isDeleting = false
    
    private let timelapseService = TimelapseService()
    
    enum LogLevel {
        case info
        case warning
        case error
        case success
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 20) {
                        // Заголовок
                        Text("Timelapse Generator")
                            .font(.largeTitle)
                            .bold()
                            .padding(.top)
                    
                    // Выбор фотографий
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Выберите фотографии")
                            .font(.headline)
                        
                        Text("Выберите первый и последний кадр")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Button {
                            showGalleryRangePicker = true
                        } label: {
                            HStack {
                                Image(systemName: "rectangle.and.arrow.up.right.and.arrow.down.left")
                                Text(allAssetIdentifiers.isEmpty ? "Выбрать фотографии" : "Выбрано: \(totalSelectedCount)")
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                        }
                        .sheet(isPresented: $showGalleryRangePicker) {
                            GalleryRangePickerView(
                                allAssetIdentifiers: $allAssetIdentifiers,
                                totalSelectedCount: $totalSelectedCount
                            )
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)

                    // Этап 2 (настройки и генерация) показываем только после выбора кадров
                    if allAssetIdentifiers.isEmpty {
                        Text("Сначала выберите диапазон кадров — после этого появятся настройки и кнопка генерации.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                    } else {
                    
                    // Настройка длительности
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Длительность видео")
                            .font(.headline)
                        
                        HStack(spacing: 12) {
                            Slider(value: $videoDuration, in: 1...30, step: 0.5) { _ in
                                // Обновляем текстовое поле при изменении слайдера
                                videoDurationText = String(format: "%.1f", videoDuration)
                            }
                            .tint(.blue)
                            
                            TextField("сек", text: $videoDurationText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 80)
                                .onChange(of: videoDurationText) { newValue in
                                    // Валидируем и обновляем значение при вводе
                                    if let value = Double(newValue) {
                                        let clampedValue = min(max(value, 1.0), 30.0)
                                        videoDuration = clampedValue
                                        videoDurationText = String(format: "%.1f", clampedValue)
                                    }
                                }
                                .onSubmit {
                                    // При завершении ввода валидируем значение
                                    if let value = Double(videoDurationText) {
                                        let clampedValue = min(max(value, 1.0), 30.0)
                                        videoDuration = clampedValue
                                        videoDurationText = String(format: "%.1f", clampedValue)
                                    } else {
                                        videoDurationText = String(format: "%.1f", videoDuration)
                                    }
                                }
                        }
                        
                        HStack {
                            Text("1 сек")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("30 сек")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .onAppear {
                        // Инициализируем текстовое поле при появлении
                        videoDurationText = String(format: "%.1f", videoDuration)
                    }
                    
                    // Выбор разрешения видео
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Разрешение видео")
                            .font(.headline)
                        
                        HStack(spacing: 12) {
                            ForEach(VideoResolution.allCases, id: \.self) { resolution in
                                Button {
                                    selectedResolution = resolution
                                } label: {
                                    Text(resolution.rawValue)
                                        .font(.subheadline)
                                        .fontWeight(selectedResolution == resolution ? .bold : .regular)
                                        .foregroundColor(selectedResolution == resolution ? .white : .primary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(selectedResolution == resolution ? Color.blue : Color(.systemGray5))
                                        .cornerRadius(8)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    
                    // Создание видео
                    VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Создание видео")
                                    .font(.headline)
                                Spacer()
                                if generatedVideoURL != nil {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                }
                            }
                            
                            if isGenerating {
                                VStack(alignment: .leading, spacing: 8) {
                                    ProgressView(value: generationProgress, total: 1.0)
                                    Text("Генерация видео: \(Int(generationProgress * 100))%")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            
                            Button {
                                generateTimelapse()
                            } label: {
                                HStack {
                                    if isGenerating {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                            .scaleEffect(0.8)
                                    }
                                    Text(isGenerating ? "Генерация..." : "Создать Timelapse")
                                        .font(.headline)
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    (allAssetIdentifiers.isEmpty || isGenerating) ? Color.gray : Color.green
                                )
                                .foregroundColor(.white)
                                .cornerRadius(10)
                            }
                        .disabled(allAssetIdentifiers.isEmpty || isGenerating)
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    
                    // Кнопка просмотра видео
                    if let videoURL = generatedVideoURL {
                        VStack(spacing: 12) {
                            Button {
                                showVideoPlayer = true
                            } label: {
                                HStack {
                                    Image(systemName: "play.circle.fill")
                                    Text("Просмотреть видео")
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.purple)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                            }
                            
                            // Кнопки сохранить и поделиться в один ряд
                            HStack(spacing: 12) {
                                Button {
                                    saveVideoToLibrary(url: videoURL)
                                } label: {
                                    Image(systemName: "square.and.arrow.down")
                                        .font(.system(size: 20))
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color.orange)
                                        .foregroundColor(.white)
                                        .cornerRadius(10)
                                }
                                
                                // Кнопка поделиться (AirDrop/Share Sheet)
                                if #available(iOS 16.0, *) {
                                    ShareLink(item: videoURL) {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.system(size: 20))
                                            .frame(maxWidth: .infinity)
                                            .padding()
                                            .background(Color.blue)
                                            .foregroundColor(.white)
                                            .cornerRadius(10)
                                    }
                                }
                            }
                            
                            // Кнопка удаления фотографий
                            if !allAssetIdentifiers.isEmpty {
                                Button {
                                    showDeleteConfirmation = true
                                } label: {
                                    HStack {
                                        if isDeleting {
                                            ProgressView()
                                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                                .scaleEffect(0.8)
                                        } else {
                                            Image(systemName: "trash")
                                        }
                                        Text(isDeleting ? "Удаление..." : "Удалить все выбранные фотографии")
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.red)
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                                }
                                .disabled(isDeleting)
                            }
                        }
                        .padding()
                    }
                    }
                    }
                }
                
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showVideoPlayer) {
                if let videoURL = generatedVideoURL {
                    VideoPlayerViewWithActions(
                        videoURL: videoURL,
                        onSave: { url in
                            saveVideoToLibrary(url: url)
                        }
                    )
                }
            }
            .alert(errorTitle, isPresented: $showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(errorMessage)
            }
            .alert("Удалить фотографии?", isPresented: $showDeleteConfirmation) {
                Button("Отмена", role: .cancel) { }
                Button("Удалить", role: .destructive) {
                    deleteSelectedPhotos()
                }
            } message: {
                Text("Вы уверены, что хотите удалить все \(totalSelectedCount) выбранных фотографий из галереи? Это действие нельзя отменить.")
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func generateTimelapse() {
        // Устанавливаем состояние генерации сразу, чтобы лоадер начал крутиться
        isGenerating = true
        generationProgress = 0.0
        
        guard !allAssetIdentifiers.isEmpty else {
            addLog("Нет выбранных кадров для генерации таймлапса", level: .error)
            errorMessage = "Нет выбранных кадров"
            errorTitle = "Ошибка"
            showError = true
            isGenerating = false
            return
        }
        
        addLog("Начало генерации таймлапса из \(allAssetIdentifiers.count) выбранных фотографий", level: .info)
        
        // Выбираем необходимое количество кадров через TimelapseService
        let selectedIdentifiers = timelapseService.selectRequiredFrames(
            from: allAssetIdentifiers,
            duration: videoDuration,
            frameRate: 60
        )
        
        addLog("Выбрано \(selectedIdentifiers.count) кадров из \(allAssetIdentifiers.count) для видео длительностью \(videoDuration) сек", level: .info)
        
        // Получаем PHAsset по выбранным идентификаторам
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: selectedIdentifiers, options: nil)
        
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        
        // Создаем словарь для сохранения порядка
        var assetDict: [String: PHAsset] = [:]
        for asset in assets {
            assetDict[asset.localIdentifier] = asset
        }
        
        // Сохраняем порядок из выбранных идентификаторов
        var orderedAssets: [PHAsset] = []
        for identifier in selectedIdentifiers {
            if let asset = assetDict[identifier] {
                orderedAssets.append(asset)
            }
        }
        
        guard !orderedAssets.isEmpty else {
            addLog("Не удалось получить PHAsset для выбранных идентификаторов", level: .error)
            errorMessage = "Не удалось загрузить выбранные фотографии"
            errorTitle = "Ошибка"
            showError = true
            isGenerating = false
            return
        }
        
        addLog("Получено \(orderedAssets.count) PHAsset для генерации видео", level: .info)
        
        // Вызываем сервис генерации таймлапса
        timelapseService.createTimelapse(
            from: orderedAssets,
            duration: videoDuration,
            width: selectedResolution.width,
            height: selectedResolution.height,
            progressCallback: { progress in
                DispatchQueue.main.async {
                    self.generationProgress = progress
                }
            }
        ) { result in
            DispatchQueue.main.async {
                self.isGenerating = false
                
                switch result {
                case .success(let url):
                    self.generatedVideoURL = url
                    self.generationProgress = 1.0
                    self.addLog("Таймлапс успешно создан: \(url.path)", level: .success)
                    // Автоматически открываем видео для просмотра
                    self.showVideoPlayer = true
                case .failure(let error):
                    self.errorMessage = error.localizedDescription
                    self.errorTitle = "Ошибка"
                    self.showError = true
                    self.generationProgress = 0.0
                    self.addLog("Ошибка при создании таймлапса: \(error.localizedDescription)", level: .error)
                }
            }
        }
    }
    
    private func saveVideoToLibrary(url: URL) {
        addLog("Начало сохранения видео в галерею", level: .info)
        
        PHPhotoLibrary.requestAuthorization { status in
            guard status == .authorized else {
                DispatchQueue.main.async {
                    self.errorMessage = "Нет доступа к галерее. Разрешите доступ в настройках."
                    self.errorTitle = "Ошибка"
                    self.showError = true
                    self.addLog("Отказано в доступе к галерее", level: .error)
                }
                return
            }
            
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, error in
                DispatchQueue.main.async {
                    if success {
                        self.addLog("Видео успешно сохранено в галерею", level: .success)
                        self.errorMessage = "Видео успешно сохранено в галерею"
                        self.errorTitle = "Успех"
                        self.showError = true
                    } else if let error = error {
                        self.addLog("Ошибка при сохранении видео: \(error.localizedDescription)", level: .error)
                        self.errorMessage = "Ошибка при сохранении: \(error.localizedDescription)"
                        self.errorTitle = "Ошибка"
                        self.showError = true
                    }
                }
            }
        }
    }
    
    private func deleteSelectedPhotos() {
        guard !allAssetIdentifiers.isEmpty else {
            return
        }
        
        isDeleting = true
        addLog("Начало удаления \(allAssetIdentifiers.count) фотографий из галереи", level: .info)
        
        // Проверяем разрешение на удаление
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self.isDeleting = false
                    self.errorMessage = "Нет доступа к галерее для удаления. Разрешите доступ в настройках."
                    self.errorTitle = "Ошибка доступа"
                    self.showError = true
                    self.addLog("Отказано в доступе к галерее для удаления", level: .error)
                }
                return
            }
            
            // Получаем PHAsset по идентификаторам
            let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: self.allAssetIdentifiers, options: nil)
            
            guard fetchResult.count > 0 else {
                DispatchQueue.main.async {
                    self.isDeleting = false
                    self.errorMessage = "Не удалось найти фотографии для удаления"
                    self.errorTitle = "Ошибка"
                    self.showError = true
                    self.addLog("Не найдено фотографий для удаления", level: .error)
                }
                return
            }
            
            // Удаляем фотографии
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(fetchResult)
            }) { success, error in
                DispatchQueue.main.async {
                    self.isDeleting = false
                    
                    if success {
                        // Очищаем выбранные фотографии
                        self.allAssetIdentifiers = []
                        self.totalSelectedCount = 0
                        self.generatedVideoURL = nil // Очищаем сгенерированное видео, так как исходники удалены
                        
                        self.errorMessage = "Успешно удалено \(fetchResult.count) фотографий"
                        self.errorTitle = "Готово"
                        self.showError = true
                        self.addLog("Успешно удалено \(fetchResult.count) фотографий", level: .success)
                    } else if let error = error {
                        self.errorMessage = "Ошибка при удалении: \(error.localizedDescription)"
                        self.errorTitle = "Ошибка"
                        self.showError = true
                        self.addLog("Ошибка при удалении фотографий: \(error.localizedDescription)", level: .error)
                    } else {
                        self.errorMessage = "Неизвестная ошибка при удалении"
                        self.errorTitle = "Ошибка"
                        self.showError = true
                        self.addLog("Неизвестная ошибка при удалении фотографий", level: .error)
                    }
                }
            }
        }
    }
    
    private func addLog(_ message: String, level: LogLevel = .info) {
        // Выводим в консоль Xcode
        let levelPrefix: String
        switch level {
        case .info: levelPrefix = "ℹ️ [INFO]"
        case .warning: levelPrefix = "⚠️ [WARN]"
        case .error: levelPrefix = "❌ [ERROR]"
        case .success: levelPrefix = "✅ [SUCCESS]"
        }
        print("\(levelPrefix) \(message)")
    }
    
    
}

// MARK: - Photo Picker View

struct PhotoPickerView: UIViewControllerRepresentable {
    @Binding var allAssetIdentifiers: [String]
    @Binding var totalSelectedCount: Int
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.selectionLimit = 1500
        configuration.filter = .images
        configuration.preferredAssetRepresentationMode = .current
        
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {
        // No updates needed
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPickerView
        
        init(_ parent: PhotoPickerView) {
            self.parent = parent
        }
        
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            
            // Извлекаем ТОЛЬКО assetIdentifier из результатов (не загружаем файлы)
            let allIdentifiers = results.compactMap { $0.assetIdentifier }
            
            // Выводим в лог количество выбранных файлов
            let totalCount = results.count
            let identifiersCount = allIdentifiers.count
            print("📸 PhotoPicker: Выбрано файлов - всего: \(totalCount), с идентификаторами: \(identifiersCount)")
            
            // Сохраняем исходное количество выбранных фотографий
            parent.totalSelectedCount = totalCount
            
            // Сохраняем все идентификаторы (выбор кадров будет происходить при генерации)
            parent.allAssetIdentifiers = allIdentifiers
        }
    }
}

// MARK: - Video Player View

struct VideoPlayerView: UIViewControllerRepresentable {
    let videoURL: URL
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let player = AVPlayer(url: videoURL)
        let controller = AVPlayerViewController()
        controller.player = player
        
        // Сохраняем ссылку на player в координаторе
        context.coordinator.player = player
        
        // Настраиваем зацикливание
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem
        )
        
        // Включаем автоплей после небольшой задержки, чтобы дать время загрузиться
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            player.play()
        }
        
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        // Если плеер не играет и видео загружено, запускаем автоплей
        if let player = uiViewController.player,
           player.timeControlStatus != .playing,
           player.currentItem?.status == .readyToPlay {
            player.play()
        }
    }
    
    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: Coordinator) {
        // Останавливаем воспроизведение при закрытии
        uiViewController.player?.pause()
        // Удаляем наблюдателя
        NotificationCenter.default.removeObserver(coordinator)
        coordinator.player = nil
    }
    
    class Coordinator: NSObject {
        var player: AVPlayer?
        
        @objc func playerDidFinishPlaying(notification: Notification) {
            guard let player = player else { return }
            // Перематываем на начало и воспроизводим снова
            player.seek(to: .zero) { _ in
                player.play()
            }
        }
    }
}

// MARK: - Video Player View with Actions

struct VideoPlayerViewWithActions: View {
    let videoURL: URL
    let onSave: (URL) -> Void
    
    @Environment(\.dismiss) var dismiss
    @State private var showSaveSuccess = false
    @State private var showSaveError = false
    @State private var errorMessage = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Видео плеер
                VideoPlayerView(videoURL: videoURL)
                    .frame(maxHeight: .infinity)
                
                // Кнопки действий
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Button {
                            onSave(videoURL)
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 20))
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.orange)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                        
                        // Кнопка поделиться
                        if #available(iOS 16.0, *) {
                            ShareLink(item: videoURL) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 20))
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 12)
                }
                .padding(.bottom)
                .background(Color(.systemBackground))
            }
            .navigationTitle("Предпросмотр")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") {
                        dismiss()
                    }
                }
            }
        }
    }
}

