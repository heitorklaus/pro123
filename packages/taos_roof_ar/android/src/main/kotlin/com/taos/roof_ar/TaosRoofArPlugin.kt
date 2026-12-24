package com.taos.roof_ar

import android.app.Activity
import android.content.Intent
import com.google.ar.core.ArCoreApk
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Ponte Flutter <-> ARCore.
 * - checkSupport: diz se o aparelho tem ARCore.
 * - startScan: abre a tela nativa de escaneamento e devolve o JSON das águas marcadas.
 */
class TaosRoofArPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware,
    PluginRegistry.ActivityResultListener {

    private lateinit var channel: MethodChannel
    private var binding: ActivityPluginBinding? = null
    private var pendingResult: MethodChannel.Result? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "taos_roof_ar")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkSupport" -> checkSupport(result)
            "startScan" -> startScan(result)
            else -> result.notImplemented()
        }
    }

    private fun checkSupport(result: MethodChannel.Result) {
        val activity = binding?.activity
        if (activity == null) {
            result.success(mapOf("supported" to false, "lidar" to false, "reason" to "Tela não disponível."))
            return
        }
        val availability = try {
            ArCoreApk.getInstance().checkAvailability(activity)
        } catch (e: Exception) {
            result.success(mapOf("supported" to false, "lidar" to false, "reason" to (e.message ?: "Erro ao verificar o ARCore.")))
            return
        }
        // UNKNOWN_* = ainda verificando (sem internet, por exemplo): deixamos tentar.
        val supported = availability.isSupported || availability.isTransient
        val reason = when (availability) {
            ArCoreApk.Availability.UNSUPPORTED_DEVICE_NOT_CAPABLE ->
                "Este celular não tem suporte ao ARCore (Google Play Services para RA)."
            ArCoreApk.Availability.SUPPORTED_NOT_INSTALLED,
            ArCoreApk.Availability.SUPPORTED_APK_TOO_OLD ->
                "Vamos pedir para instalar/atualizar o Google Play Services para RA."
            else -> ""
        }
        result.success(mapOf("supported" to supported, "lidar" to false, "platform" to "arcore", "reason" to reason))
    }

    private fun startScan(result: MethodChannel.Result) {
        val activity = binding?.activity
        if (activity == null) {
            result.error("no_activity", "Tela não disponível.", null)
            return
        }
        if (pendingResult != null) {
            result.error("busy", "Já existe um escaneamento aberto.", null)
            return
        }
        pendingResult = result
        activity.startActivityForResult(Intent(activity, RoofScanActivity::class.java), REQUEST_CODE)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pendingResult ?: return true
        pendingResult = null
        val error = data?.getStringExtra(RoofScanActivity.EXTRA_ERROR)
        when {
            error != null -> result.error("scan_error", error, null)
            resultCode == Activity.RESULT_OK -> result.success(data?.getStringExtra(RoofScanActivity.EXTRA_RESULT))
            else -> result.success(null)
        }
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        binding?.removeActivityResultListener(this)
        binding = null
    }

    companion object {
        private const val REQUEST_CODE = 47021
    }
}
