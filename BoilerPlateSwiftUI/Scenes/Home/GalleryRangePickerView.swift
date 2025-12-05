//
//  GalleryRangePickerView.swift
//  BoilerPlateSwiftUI
//
//  Created for range-based photo selection from gallery.
//

import SwiftUI
import Photos

@available(iOS 16.0, *)
struct GalleryRangePickerView: View {
    @Binding var allAssetIdentifiers: [String]
    @Binding var totalSelectedCount: Int
    @Environment(\.dismiss) var dismiss
    
    @State private var photoAssets: [PHAsset] = []
    @State private var isLoading = true
    @State private var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @State private var firstSelectedIndex: Int? = nil
    @State private var lastSelectedIndex: Int? = nil
    @State private var showError = false
    @State private var errorMessage = ""
    
    private let columns = [
        GridItem(.adaptive(minimum: 100), spacing: 2)
    ]
    
    var body: some View {
        NavigationView {
            ZStack {
                if authorizationStatus == .authorized || authorizationStatus == .limited {
                    if isLoading {
                        ProgressView("Загрузка фотографий...")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if photoAssets.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                            Text("Нет фотографий в галерее")
                                .font(.headline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 0) {
                            // Инструкция
                            VStack(alignment: .leading, spacing: 8) {
                                if firstSelectedIndex == nil {
                                    Text("Выберите первый кадр")
                                        .font(.headline)
                                        .foregroundColor(.blue)
                                } else if lastSelectedIndex == nil {
                                    Text("Выберите последний кадр")
                                        .font(.headline)
                                        .foregroundColor(.green)
                                } else {
                                    let rangeCount = abs((lastSelectedIndex ?? 0) - (firstSelectedIndex ?? 0)) + 1
                                    Text("Выбрано: \(rangeCount) фотографий")
                                        .font(.headline)
                                        .foregroundColor(.green)
                                }
                                
                                if firstSelectedIndex != nil && lastSelectedIndex != nil {
                                    Text("Все фотографии между выбранными кадрами будут включены в таймлапс")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.systemGray6))
                            
                            // Сетка фотографий
                            ScrollView {
                                LazyVGrid(columns: columns, spacing: 2) {
                                    ForEach(Array(photoAssets.enumerated()), id: \.element.localIdentifier) { index, asset in
                                        PhotoThumbnailView(
                                            asset: asset,
                                            index: index,
                                            isFirstSelected: firstSelectedIndex == index,
                                            isLastSelected: lastSelectedIndex == index,
                                            isInRange: isInSelectedRange(index: index)
                                        ) {
                                            handlePhotoSelection(at: index)
                                        }
                                    }
                                }
                                .padding(.horizontal, 2)
                            }
                        }
                    }
                } else if authorizationStatus == .denied || authorizationStatus == .restricted {
                    VStack(spacing: 20) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                        Text("Нет доступа к галерее")
                            .font(.headline)
                        Text("Разрешите доступ к фотографиям в настройках приложения")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView("Запрос доступа...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Выбор диапазона")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") {
                        applySelection()
                    }
                    .disabled(firstSelectedIndex == nil || lastSelectedIndex == nil)
                }
            }
            .alert("Ошибка", isPresented: $showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(errorMessage)
            }
            .onAppear {
                requestPhotoLibraryAccess()
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func requestPhotoLibraryAccess() {
        if #available(iOS 14, *) {
            authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            
            if authorizationStatus == .notDetermined {
                PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                    DispatchQueue.main.async {
                        authorizationStatus = status
                        if status == .authorized || status == .limited {
                            loadPhotos()
                        }
                    }
                }
            } else if authorizationStatus == .authorized || authorizationStatus == .limited {
                loadPhotos()
            }
        } else {
            // Для iOS 13 и ниже используем старый API
            authorizationStatus = PHPhotoLibrary.authorizationStatus()
            
            if authorizationStatus == .notDetermined {
                PHPhotoLibrary.requestAuthorization { status in
                    DispatchQueue.main.async {
                        authorizationStatus = status
                        if status == .authorized {
                            loadPhotos()
                        }
                    }
                }
            } else if authorizationStatus == .authorized {
                loadPhotos()
            }
        }
    }
    
    private func loadPhotos() {
        isLoading = true
        
        DispatchQueue.global(qos: .userInitiated).async {
            let fetchOptions = PHFetchOptions()
            fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            fetchOptions.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
            
            let fetchResult = PHAsset.fetchAssets(with: fetchOptions)
            var assets: [PHAsset] = []
            
            fetchResult.enumerateObjects { asset, _, _ in
                assets.append(asset)
            }
            
            DispatchQueue.main.async {
                self.photoAssets = assets
                self.isLoading = false
            }
        }
    }
    
    private func handlePhotoSelection(at index: Int) {
        if firstSelectedIndex == nil {
            // Выбираем первый кадр
            firstSelectedIndex = index
            lastSelectedIndex = nil
        } else if lastSelectedIndex == nil {
            // Выбираем последний кадр
            if index == firstSelectedIndex {
                // Если кликнули на тот же кадр, сбрасываем выбор
                firstSelectedIndex = nil
            } else {
                lastSelectedIndex = index
            }
        } else {
            // Если оба кадра уже выбраны, начинаем новый выбор
            firstSelectedIndex = index
            lastSelectedIndex = nil
        }
    }
    
    private func isInSelectedRange(index: Int) -> Bool {
        guard let first = firstSelectedIndex, let last = lastSelectedIndex else {
            return false
        }
        
        let start = min(first, last)
        let end = max(first, last)
        
        return index >= start && index <= end
    }
    
    private func applySelection() {
        guard let first = firstSelectedIndex, let last = lastSelectedIndex else {
            errorMessage = "Выберите первый и последний кадр"
            showError = true
            return
        }
        
        let start = min(first, last)
        let end = max(first, last)
        
        // Получаем все идентификаторы между выбранными кадрами
        let selectedIdentifiers = photoAssets[start...end].map { $0.localIdentifier }
        
        allAssetIdentifiers = selectedIdentifiers
        totalSelectedCount = selectedIdentifiers.count
        
        dismiss()
    }
}

// MARK: - Photo Thumbnail View

@available(iOS 16.0, *)
struct PhotoThumbnailView: View {
    let asset: PHAsset
    let index: Int
    let isFirstSelected: Bool
    let isLastSelected: Bool
    let isInRange: Bool
    let onTap: () -> Void
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        ZStack {
            if let thumbnail = thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 100, height: 100)
                    .clipped()
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 100, height: 100)
            }
            
            // Индикатор выбора
            if isFirstSelected {
                VStack {
                    HStack {
                        Text("ПЕРВЫЙ")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white)
                            .padding(4)
                            .background(Color.blue)
                            .cornerRadius(4)
                        Spacer()
                    }
                    Spacer()
                }
                .padding(4)
            }
            
            if isLastSelected {
                VStack {
                    Spacer()
                    HStack {
                        Text("ПОСЛЕДНИЙ")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white)
                            .padding(4)
                            .background(Color.green)
                            .cornerRadius(4)
                        Spacer()
                    }
                }
                .padding(4)
            }
            
            // Подсветка диапазона
            if isInRange && !isFirstSelected && !isLastSelected {
                Rectangle()
                    .fill(Color.blue.opacity(0.3))
            }
            
            // Рамка для выбранных кадров
            if isFirstSelected || isLastSelected {
                Rectangle()
                    .stroke(isFirstSelected ? Color.blue : Color.green, lineWidth: 4)
            }
        }
        .frame(width: 100, height: 100)
        .onTapGesture {
            onTap()
        }
        .onAppear {
            loadThumbnail()
        }
    }
    
    private func loadThumbnail() {
        let imageManager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isSynchronous = false
        
        let targetSize = CGSize(width: 200, height: 200)
        
        imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            DispatchQueue.main.async {
                self.thumbnail = image
            }
        }
    }
}

