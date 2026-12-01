package com.margelo.nitro.camera.extensions

import android.graphics.ImageFormat
import android.hardware.camera2.CameraCharacteristics
import android.util.Size

fun CameraCharacteristics.getStreamSizes(): Array<Size> {
  val streams =
    this[CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP]
      ?: return emptyArray()
  val analysisFormats = arrayOf(ImageFormat.PRIVATE, ImageFormat.YUV_420_888, ImageFormat.YV12)
  val sizes = analysisFormats.flatMap { streams.getOutputSizes(it).toListOrEmpty() }
  return sizes.distinct().toTypedArray()
}
