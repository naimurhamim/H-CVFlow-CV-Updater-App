package dev.naimurrashid.cv_writer

import androidx.core.content.FileProvider

/**
 * Dedicated FileProvider for sharing downloaded release APKs with the Android
 * package installer without colliding with plugin FileProviders.
 */
class ApkInstallerFileProvider : FileProvider()
