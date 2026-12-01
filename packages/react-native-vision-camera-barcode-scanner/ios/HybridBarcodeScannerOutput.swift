//
//  HybridBarcodeScannerOutput.swift
//  VisionCameraBarcodeScanner
//
//  Created by Marc Rousavy on 08.02.26.
//

import AVFoundation
import MLKitBarcodeScanning
import MLKitVision
import NitroModules
import VisionCamera

final class HybridBarcodeScannerOutput: HybridCameraOutputSpec, NativeCameraOutput {
  private let scanner: BarcodeScanner
  private let onBarcodeScanned: (_ barcodes: [any HybridBarcodeSpec]) -> Void
  private let onError: (_ error: Error) -> Void
  private var isScanning = false
  private var delegate: BarcodeScannerDelegate? = nil
  private let queue: DispatchQueue
  private var generation: UInt64 = 0
  private let generationLock = NSLock()
  let output: AVCaptureVideoDataOutput
  let requiresAudioInput: Bool = false
  let requiresDepthFormat: Bool = false
  let mediaType: MediaType = .video
  var outputOrientation: CameraOrientation = .up
  var currentResolution: Size? {
    guard let connection = output.connection(with: .video) else { return nil }
    return connection.inputStreamResolution
  }

  let streamType: StreamType = .video
  var targetResolution: ResolutionRule {
    // TODO: Is this a good size for ML? Lower? Higher?
    //       Maybe a good point to refactor the resolution/format
    //       negotiation in the Constraint system - not sure if all
    //       CameraOutputs should participate in negotiating sizes?
    return .closestTo(Size(width: 720.0, height: 1280.0))
  }

  init(options: BarcodeScannerOutputOptions) {
    self.scanner = BarcodeScanner.barcodeScanner(options: options.toMLKitOptions())
    self.onBarcodeScanned = options.onBarcodeScanned
    self.onError = options.onError
    self.queue = DispatchQueue(label: "com.margelo.camera.barcodescanner")
    self.output = AVCaptureVideoDataOutput()
    super.init()

    // set delegate
    self.delegate = BarcodeScannerDelegate(onSampleBuffer: { [weak self] buffer in
      self?.scan(buffer)
    })
    self.output.setSampleBufferDelegate(delegate, queue: queue)
    self.output.alwaysDiscardsLateVideoFrames = true
    if #available(iOS 17.0, *), options.outputResolution != .full {
      self.output.automaticallyConfiguresOutputBufferDimensions = false
      self.output.deliversPreviewSizedOutputBuffers = true
    }
  }

  private func scan(_ buffer: CMSampleBuffer) {
    if isScanning { return }

    // Capture the generation at the start of processing.
    // If the session is reconfigured while MLKit is scanning,
    // the callback will be dropped silently.
    generationLock.lock()
    let scanGeneration = self.generation
    generationLock.unlock()

    // prepare MLImage
    isScanning = true
    guard let image = MLImage(sampleBuffer: buffer) else {
      isScanning = false
      onError(RuntimeError.error(withMessage: "Failed to convert CMSampleBuffer to MLImage!"))
      return
    }
    image.orientation = outputOrientation.toUIImageOrientation()
    // start scanning
    scanner.process(image) { [weak self] barcodes, error in
      guard let self else { return }
      self.isScanning = false

      // Drop results if the session was reconfigured during the scan
      self.generationLock.lock()
      let currentGeneration = self.generation
      self.generationLock.unlock()
      guard scanGeneration == currentGeneration else {
        return
      }

      if let barcodes {
        // scanned x barcodes!
        let hybridBarcodes: [any HybridBarcodeSpec] = barcodes.map { HybridBarcode(barcode: $0) }
        self.onBarcodeScanned(hybridBarcodes)
      }
      if let error {
        // error
        self.onError(error)
      }
    }
  }

  func configure(config: OutputConfiguration) {
    // Invalidate any in-flight scans from the previous session configuration
    generationLock.lock()
    generation &+= 1
    generationLock.unlock()
    guard let connection = self.output.connection(with: .video) else {
      return
    }
    connection.preferredVideoStabilizationMode = .off
  }
}
