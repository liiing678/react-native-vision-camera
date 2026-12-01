package com.margelo.nitro.camera.extensions

import android.hardware.camera2.CameraCharacteristics
import android.util.Log
import androidx.annotation.OptIn
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalLensFacing
import androidx.camera.lifecycle.ProcessCameraProvider
import com.margelo.nitro.camera.TargetCameraPosition

private const val TAG = "CameraDefaultSelector"

@OptIn(ExperimentalLensFacing::class)
fun ProcessCameraProvider.getDefaultCamera(position: TargetCameraPosition): CameraInfo {
  val selector =
    when (position) {
      TargetCameraPosition.FRONT -> CameraSelector.DEFAULT_FRONT_CAMERA
      TargetCameraPosition.BACK -> CameraSelector.DEFAULT_BACK_CAMERA
      TargetCameraPosition.EXTERNAL ->
        CameraSelector
          .Builder()
          .requireLensFacing(CameraSelector.LENS_FACING_EXTERNAL)
          .build()
    }

  val defaultCamera = getCameraInfo(selector)
  if (isCameraUsable(defaultCamera)) {
    Log.i(TAG, "Default ${position.name} camera selected: ${defaultCamera.cameraIdOrNull}")
    return defaultCamera
  }

  Log.w(
    TAG,
    "Default ${position.name} camera (${defaultCamera.cameraIdOrNull}) has no usable output sizes – falling back",
  )

  val lensFacing = when (position) {
    TargetCameraPosition.FRONT -> CameraSelector.LENS_FACING_FRONT
    TargetCameraPosition.BACK -> CameraSelector.LENS_FACING_BACK
    TargetCameraPosition.EXTERNAL -> CameraSelector.LENS_FACING_EXTERNAL
  }

  val candidates = availableCameraInfos.filter { it.lensFacing == lensFacing && isCameraUsable(it) }
  if (candidates.isEmpty()) {
    Log.e(TAG, "No usable ${position.name} camera found – returning original default anyway")
    return defaultCamera
  }

  val picked = candidates.first()
  Log.i(TAG, "Fallback ${position.name} camera selected: ${picked.cameraIdOrNull} (${candidates.size} usable of this facing)")
  return picked
}

private fun isCameraUsable(cameraInfo: CameraInfo): Boolean {
  val characteristics = try {
    cameraInfo.cameraCharacteristics
  } catch (_: IllegalArgumentException) {
    return true
  }

  val streamMap = characteristics[CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP] ?: return false
  val outputFormats = streamMap.outputFormats ?: return false
  if (outputFormats.isEmpty()) return false

  val hasUsableSize = outputFormats.any { format ->
    val sizes = streamMap.getOutputSizes(format) ?: return@any false
    sizes.any { it.width > 0 && it.height > 0 }
  }
  if (!hasUsableSize) {
    Log.w(TAG, "Camera ${cameraInfo.cameraIdOrNull}: SCALER_STREAM_CONFIGURATION_MAP present but all output sizes are zero or missing")
    return false
  }

  return true
}
