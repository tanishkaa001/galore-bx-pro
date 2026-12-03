package com.moko.ft.nordic

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.NonNull
import androidx.localbroadcastmanager.content.LocalBroadcastManager
import com.moko.ft.nordic.dfu.DfuServiceNordic
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import no.nordicsemi.android.dfu.DfuBaseService
import no.nordicsemi.android.dfu.DfuProgressListener
import no.nordicsemi.android.dfu.DfuProgressListenerAdapter
import no.nordicsemi.android.dfu.DfuServiceInitiator
import no.nordicsemi.android.dfu.DfuServiceListenerHelper

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.moko.ft.nordic/dfu"
    private val eventChannelName = "com.moko.ft.nordic/dfu_events"
    private val logTag = "BXP-Nordic-DFU"

    private var eventSink: EventChannel.EventSink? = null
    private var listenerRegistered = false
    private var dfuInProgress = false
    private var isUpgrading = false
    private var deviceConnectCount = 0
    private var lastDeviceConnectingAt = 0L
    private var lastAddress: String? = null
    private var lastZipPath: String? = null
    private var lastDeviceName: String? = null
    private var isUpgradeDisconnected = false

    private val retryHandler = Handler(Looper.getMainLooper())
    private var retryRunnable: Runnable? = null

    private val dfuListener: DfuProgressListener = object : DfuProgressListenerAdapter() {
        override fun onDeviceConnecting(deviceAddress: String) {
            val now = System.currentTimeMillis()
            // DfuBaseService may reconnect rapidly on error 133; debounce to match native retry semantics.
            if (now - lastDeviceConnectingAt > 2000L) {
                deviceConnectCount++
                lastDeviceConnectingAt = now
            }
            Log.d(logTag, "onDeviceConnecting count=$deviceConnectCount address=$deviceAddress")
            eventSink?.success(mapOf("type" to "status", "status" to "Connecting..."))
            if (deviceConnectCount > 3) {
                Log.w(logTag, "connect attempts exceeded, aborting DFU")
                abortDfu()
                dfuInProgress = false
                isUpgrading = false
                cancelPendingRetry()
                eventSink?.success(mapOf("type" to "error", "message" to "Error:DFU Failed"))
            }
        }

        override fun onDfuProcessStarting(deviceAddress: String) {
            isUpgrading = true
            Log.d(logTag, "onDfuProcessStarting address=$deviceAddress")
            eventSink?.success(mapOf("type" to "status", "status" to "DfuProcessStarting..."))
        }

        override fun onEnablingDfuMode(deviceAddress: String) {
            eventSink?.success(mapOf("type" to "status", "status" to "EnablingDfuMode..."))
        }

        override fun onFirmwareValidating(deviceAddress: String) {
            eventSink?.success(mapOf("type" to "status", "status" to "FirmwareValidating..."))
        }

        override fun onProgressChanged(
            deviceAddress: String,
            percent: Int,
            speed: Float,
            avgSpeed: Float,
            currentPart: Int,
            partsTotal: Int
        ) {
            eventSink?.success(
                mapOf(
                    "type" to "progress",
                    "percent" to percent,
                    "status" to "Progress:${percent}%"
                )
            )
        }

        override fun onDfuCompleted(deviceAddress: String) {
            Log.d(logTag, "onDfuCompleted address=$deviceAddress")
            dfuInProgress = false
            isUpgrading = false
            cancelPendingRetry()
            eventSink?.success(mapOf("type" to "completed"))
        }

        override fun onDfuAborted(deviceAddress: String) {
            Log.w(logTag, "onDfuAborted address=$deviceAddress")
            eventSink?.success(mapOf("type" to "status", "status" to "DfuAborted..."))
        }

        override fun onError(deviceAddress: String, error: Int, errorType: Int, message: String) {
            Log.w(
                logTag,
                "onError error=$error type=$errorType message=$message upgradeDisconnected=$isUpgradeDisconnected"
            )
            // DeviceInfoActivity: only BXP-DH01 / BXP-DH_W7 / BXP-D04 disconnect and re-advertise as MK_OTA.
            if (!isUpgradeDisconnected) return

            val zipPath = lastZipPath
            val address = lastAddress
            if (!dfuInProgress || zipPath.isNullOrBlank() || address.isNullOrBlank()) {
                return
            }
            cancelPendingRetry()
            retryRunnable = Runnable {
                deviceConnectCount = 0
                lastDeviceConnectingAt = 0L
                Log.d(logTag, "retrying DFU after disconnect-type OTA error")
                launchDfuService(applicationContext, address, zipPath, lastDeviceName)
            }
            retryHandler.postDelayed(retryRunnable!!, 3000)
        }
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    ensureListenerRegistered()
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val address = call.argument<String>("address")
                    val filePath = call.argument<String>("filePath")
                    val deviceName = call.argument<String>("deviceName")
                    val upgradeDisconnected = call.argument<Boolean>("isUpgradeDisconnected") ?: false
                    if (address.isNullOrBlank() || filePath.isNullOrBlank()) {
                        result.error("invalid_args", "address/filePath required", null)
                        return@setMethodCallHandler
                    }
                    try {
                        lastAddress = address
                        lastZipPath = filePath
                        lastDeviceName = deviceName
                        isUpgradeDisconnected = upgradeDisconnected
                        deviceConnectCount = 0
                        lastDeviceConnectingAt = 0L
                        dfuInProgress = true
                        isUpgrading = false
                        cancelPendingRetry()
                        startDfu(applicationContext, address, filePath, deviceName)
                        result.success(null)
                    } catch (e: Throwable) {
                        dfuInProgress = false
                        isUpgrading = false
                        result.error("dfu_start_failed", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun ensureListenerRegistered() {
        if (listenerRegistered) return
        DfuServiceListenerHelper.registerProgressListener(this, dfuListener)
        listenerRegistered = true
    }

    private fun startDfu(context: Context, address: String, zipPath: String, deviceName: String?) {
        ensureListenerRegistered()
        launchDfuService(context, address, zipPath, deviceName)
        eventSink?.success(mapOf("type" to "status", "status" to "Waiting..."))
    }

    private fun launchDfuService(
        context: Context,
        address: String,
        zipPath: String,
        deviceName: String?
    ) {
        val starter = DfuServiceInitiator(address)
            .setKeepBond(false)
            .setDisableNotification(true)
        if (!deviceName.isNullOrBlank()) {
            starter.setDeviceName(deviceName)
        }
        starter.setZip(null, zipPath)
        starter.start(context, DfuServiceNordic::class.java)
    }

    private fun abortDfu() {
        val abortAction = Intent(DfuBaseService.BROADCAST_ACTION).apply {
            putExtra(DfuBaseService.EXTRA_ACTION, DfuBaseService.ACTION_ABORT)
        }
        LocalBroadcastManager.getInstance(this).sendBroadcast(abortAction)
    }

    private fun cancelPendingRetry() {
        retryRunnable?.let { retryHandler.removeCallbacks(it) }
        retryRunnable = null
    }

    override fun onDestroy() {
        cancelPendingRetry()
        if (listenerRegistered) {
            DfuServiceListenerHelper.unregisterProgressListener(this, dfuListener)
            listenerRegistered = false
        }
        super.onDestroy()
    }
}
