package com.subbiahminerals.smc_eway_bill

import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "com.subbiahminerals.smc_eway_bill/whatsapp"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "sharePdfToWhatsApp") {
                    val pdfBytes = call.argument<ByteArray>("pdfBytes")
                    val fileName = call.argument<String>("fileName") ?: "SMC_Bill.pdf"
                    val phone = call.argument<String>("phone") ?: ""
                    val message = call.argument<String>("message") ?: ""
                    val targetCustomer = call.argument<Boolean>("targetCustomer") ?: true

                    if (pdfBytes == null || pdfBytes.isEmpty()) {
                        result.error("INVALID_PDF", "PDF bytes are empty.", null)
                        return@setMethodCallHandler
                    }

                    val launched = sharePdfToWhatsApp(
                        pdfBytes = pdfBytes,
                        fileName = fileName,
                        rawPhone = phone,
                        message = message,
                        targetCustomer = targetCustomer,
                    )
                    if (launched) {
                        result.success(true)
                    } else {
                        result.error("WHATSAPP_UNAVAILABLE", "WhatsApp is not installed on this device.", null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun sharePdfToWhatsApp(
        pdfBytes: ByteArray,
        fileName: String,
        rawPhone: String,
        message: String,
        targetCustomer: Boolean,
    ): Boolean {
        val targetPackage = findInstalledWhatsAppPackage() ?: return false

        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val file = File(applicationContext.cacheDir, safeName)
        file.writeBytes(pdfBytes)

        val authority = "${applicationContext.packageName}.fileprovider"
        val contentUri = FileProvider.getUriForFile(this, authority, file)

        val digits = rawPhone.replace(Regex("[^0-9]"), "")
        val normalizedPhone = when {
            digits.length == 10 -> "91$digits"
            digits.length > 10 -> digits
            else -> ""
        }

        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "application/pdf"
            setPackage(targetPackage)
            putExtra(Intent.EXTRA_STREAM, contentUri)
            putExtra(Intent.EXTRA_TEXT, message)
            if (targetCustomer && normalizedPhone.isNotEmpty()) {
                putExtra("jid", "$normalizedPhone@s.whatsapp.net")
            }
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        return try {
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun findInstalledWhatsAppPackage(): String? {
        val candidates = listOf("com.whatsapp", "com.whatsapp.w4b")
        for (pkg in candidates) {
            try {
                packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
                return pkg
            } catch (_: PackageManager.NameNotFoundException) {
                // try next
            } catch (_: NoSuchMethodError) {
                @Suppress("DEPRECATION")
                try {
                    packageManager.getPackageInfo(pkg, 0)
                    return pkg
                } catch (_: PackageManager.NameNotFoundException) {
                    // try next
                }
            }
        }
        return null
    }
}
