//
//  TimelapseService.swift
//  BoilerPlateSwiftUI
//
//  Created for timelapse video generation.
//

import AVFoundation
import UIKit
import Photos

class TimelapseService {
    
    // MARK: - Constants
    private let frameRate: Int32 = 30
    
    // MARK: - Public Methods
    
    /// Выбирает необходимое количество кадров из списка идентификаторов
    /// - Parameters:
    ///   - identifiers: Массив всех идентификаторов
    ///   - duration: Длительность видео в секундах
    ///   - frameRate: Частота кадров (по умолчанию 60)
    /// - Returns: Массив выбранных идентификаторов
    func selectRequiredFrames(from identifiers: [String], duration: TimeInterval, frameRate: Int = 60) -> [String] {
        guard !identifiers.isEmpty else {
            return []
        }
        
        let requiredFrames = Int(duration * Double(frameRate))
        
        if identifiers.count <= requiredFrames {
            // Если идентификаторов меньше или равно нужному количеству - используем все
            return identifiers
        }
        
        // Равномерно выбираем кадры так, чтобы первый и последний всегда попадали в видео
        guard requiredFrames >= 2 else {
            return [identifiers[0], identifiers[identifiers.count - 1]]
        }
        let step = Double(identifiers.count - 1) / Double(requiredFrames - 1)
        let selected = (0..<requiredFrames).map { identifiers[Int((Double($0) * step).rounded())] }
        
        return selected
    }
    
    /// Генерирует timelapse видео из массива PHAsset
    /// - Parameters:
    ///   - assets: Массив PHAsset для создания видео
    ///   - duration: Желаемая длительность видео в секундах
    ///   - width: Ширина видео в пикселях
    ///   - height: Высота видео в пикселях
    ///   - progressCallback: Замыкание для обновления прогресса (0.0 - 1.0)
    ///   - completion: Замыкание с результатом (URL видео или ошибка)
    func createTimelapse(
        from assets: [PHAsset],
        duration: TimeInterval,
        width: Int,
        height: Int,
        progressCallback: ((Double) -> Void)? = nil,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        guard !assets.isEmpty else {
            completion(.failure(TimelapseError.noImages))
            return
        }
        
        // Вычисляем длительность каждого кадра
        let frameDuration = duration / Double(assets.count)
        let frameTime = CMTime(seconds: frameDuration, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        
        // Создаем временный файл для видео
        let outputURL = createTemporaryVideoURL()
        
        // Настраиваем writer
        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .mp4) else {
            completion(.failure(TimelapseError.writerCreationFailed))
            return
        }
        
        // Настройки видео (H.265/HEVC)
        // Profile level не обязателен - система выберет подходящий автоматически
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 8_000_000 // 8 Mbps
            ]
        ]
        
        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        writerInput.expectsMediaDataInRealTime = false
        
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        
        guard writer.canAdd(writerInput) else {
            completion(.failure(TimelapseError.cannotAddInput))
            return
        }
        
        writer.add(writerInput)
        
        // Запускаем генерацию в фоновом потоке
        DispatchQueue.global(qos: .userInitiated).async {
            guard writer.startWriting() else {
                DispatchQueue.main.async {
                    completion(.failure(TimelapseError.writerStartFailed))
                }
                return
            }
            
            writer.startSession(atSourceTime: .zero)
            
            var frameCount: Int64 = 0
            let totalFrames = assets.count
            let imageManager = PHImageManager.default()
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.isSynchronous = true // Синхронная загрузка для последовательной обработки
            options.resizeMode = .none
            
            // Обрабатываем батчами для оптимизации памяти
            let batchSize = 10
            var currentBatch: [PHAsset] = []
            
            for (index, asset) in assets.enumerated() {
                currentBatch.append(asset)
                
                // Обрабатываем батч когда он заполнен или это последний элемент
                if currentBatch.count >= batchSize || index == assets.count - 1 {
                    autoreleasepool {
                        for batchAsset in currentBatch {
                            var loadedImage: UIImage?
                            
                            // Загружаем изображение из PHAsset синхронно
                            // При isSynchronous = true callback вызывается синхронно
                            imageManager.requestImage(
                                for: batchAsset,
                                targetSize: CGSize(width: width, height: height),
                                contentMode: .aspectFill,
                                options: options
                            ) { image, info in
                                loadedImage = image
                            }
                            
                            guard let image = loadedImage else {
                                DispatchQueue.main.async {
                                    completion(.failure(TimelapseError.frameAppendFailed))
                                }
                                return
                            }
                            
                            // Обрабатываем изображение
                            guard let pixelBuffer = self.createPixelBuffer(from: image, width: width, height: height) else {
                                DispatchQueue.main.async {
                                    completion(.failure(TimelapseError.frameAppendFailed))
                                }
                                return
                            }
                            
                            let presentationTime = CMTimeMultiply(frameTime, multiplier: Int32(frameCount))
                            
                            // Ждем готовности input
                            while !writerInput.isReadyForMoreMediaData {
                                Thread.sleep(forTimeInterval: 0.1)
                            }
                            
                            // Добавляем кадр
                            if !adaptor.append(pixelBuffer, withPresentationTime: presentationTime) {
                                DispatchQueue.main.async {
                                    completion(.failure(TimelapseError.frameAppendFailed))
                                }
                                return
                            }
                            
                            frameCount += 1
                            
                            // Обновляем прогресс
                            let progress = Double(frameCount) / Double(totalFrames)
                            DispatchQueue.main.async {
                                progressCallback?(progress)
                            }
                        }
                    }
                    
                    // Очищаем батч после обработки
                    currentBatch.removeAll()
                }
            }
            
            // Завершаем запись
            writerInput.markAsFinished()
            // Без этого последний кадр получает нулевую длительность и в видео не виден
            writer.endSession(atSourceTime: CMTime(seconds: duration, preferredTimescale: CMTimeScale(NSEC_PER_SEC)))
            writer.finishWriting { [weak self] in
                DispatchQueue.main.async {
                    if writer.status == .completed {
                        completion(.success(outputURL))
                    } else if let error = writer.error {
                        completion(.failure(error))
                    } else {
                        completion(.failure(TimelapseError.unknown))
                    }
                }
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func createTemporaryVideoURL() -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = "timelapse_\(UUID().uuidString).mp4"
        return tempDir.appendingPathComponent(fileName)
    }
    
    private func createPixelBuffer(from image: UIImage, width: Int, height: Int) -> CVPixelBuffer? {
        // Исправляем ориентацию изображения
        let fixedImage = fixImageOrientation(image)
        
        let attrs = [
            kCVPixelBufferCGImageCompatibilityKey: kCFBooleanTrue!,
            kCVPixelBufferCGBitmapContextCompatibilityKey: kCFBooleanTrue!
        ] as CFDictionary
        
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32ARGB,
            attrs,
            &pixelBuffer
        )
        
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else {
            return nil
        }
        
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        
        guard let ctx = context else {
            return nil
        }
        
        // Масштабируем и центрируем изображение
        ctx.interpolationQuality = .high
        let imageRect = calculateAspectFitRect(
            imageSize: fixedImage.size,
            targetSize: CGSize(width: width, height: height)
        )
        ctx.draw(fixedImage.cgImage!, in: imageRect)
        
        return buffer
    }
    
    private func fixImageOrientation(_ image: UIImage) -> UIImage {
        // Если изображение уже правильно ориентировано, возвращаем как есть
        if image.imageOrientation == .up {
            return image
        }
        
        // Создаем новое изображение с правильной ориентацией
        UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
        image.draw(in: CGRect(origin: .zero, size: image.size))
        let normalizedImage = UIGraphicsGetImageFromCurrentImageContext() ?? image
        UIGraphicsEndImageContext()
        
        return normalizedImage
    }
    
    private func calculateAspectFitRect(imageSize: CGSize, targetSize: CGSize) -> CGRect {
        let imageAspect = imageSize.width / imageSize.height
        let targetAspect = targetSize.width / targetSize.height
        
        var rect = CGRect.zero
        
        if imageAspect > targetAspect {
            // Изображение шире - подгоняем по ширине
            rect.size.width = targetSize.width
            rect.size.height = targetSize.width / imageAspect
            rect.origin.x = 0
            rect.origin.y = (targetSize.height - rect.size.height) / 2
        } else {
            // Изображение выше - подгоняем по высоте
            rect.size.width = targetSize.height * imageAspect
            rect.size.height = targetSize.height
            rect.origin.x = (targetSize.width - rect.size.width) / 2
            rect.origin.y = 0
        }
        
        return rect
    }
}

// MARK: - Errors

enum TimelapseError: LocalizedError {
    case noImages
    case writerCreationFailed
    case cannotAddInput
    case writerStartFailed
    case frameAppendFailed
    case unknown
    
    var errorDescription: String? {
        switch self {
        case .noImages:
            return "Нет изображений для создания видео"
        case .writerCreationFailed:
            return "Не удалось создать видеописатель"
        case .cannotAddInput:
            return "Не удалось добавить входной поток"
        case .writerStartFailed:
            return "Не удалось начать запись видео"
        case .frameAppendFailed:
            return "Не удалось добавить кадр в видео"
        case .unknown:
            return "Неизвестная ошибка"
        }
    }
}

