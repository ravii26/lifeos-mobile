package com.example.lifeos_mobile

import android.app.Activity
import android.content.Intent
import android.os.Build
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * "ally/health": steps, sleep and workouts from Health Connect (plan Part H,
 * tracking without reporting). Read only, and only what the person allows in
 * Health Connect's own screen. Nothing is written, and nothing leaves the
 * phone except what Ally shows back to them.
 */
class HealthChannel(private val activity: Activity) {
    private var askResult: MethodChannel.Result? = null

    private val wanted = setOf(
        HealthPermission.getReadPermission(StepsRecord::class),
        HealthPermission.getReadPermission(SleepSessionRecord::class),
        HealthPermission.getReadPermission(ExerciseSessionRecord::class),
    )

    private fun available(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && HealthConnectClient.getSdkStatus(activity) == HealthConnectClient.SDK_AVAILABLE

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "ally/health").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> {
                    if (!available()) return@setMethodCallHandler result.success("unavailable")
                    CoroutineScope(Dispatchers.Main).launch {
                        try {
                            val granted = HealthConnectClient.getOrCreate(activity).permissionController.getGrantedPermissions()
                            result.success(if (granted.containsAll(wanted)) "granted" else if (granted.isEmpty()) "notAsked" else "some")
                        } catch (e: Exception) {
                            result.success("unavailable")
                        }
                    }
                }
                "ask" -> {
                    if (!available()) return@setMethodCallHandler result.success(false)
                    askResult?.success(false)
                    askResult = result
                    try {
                        val contract = PermissionController.createRequestPermissionResultContract()
                        activity.startActivityForResult(contract.createIntent(activity, wanted), ASK_HEALTH)
                    } catch (e: Exception) {
                        askResult = null
                        result.success(false)
                    }
                }
                "read" -> {
                    if (!available()) return@setMethodCallHandler result.success(null)
                    CoroutineScope(Dispatchers.Main).launch {
                        try {
                            result.success(read(call.argument<Int>("days") ?: 14))
                        } catch (e: Exception) {
                            // Not allowed yet, or Health Connect is busy: the app works without it.
                            result.success(null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** From MainActivity.onActivityResult. True when it was this request. */
    fun onResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != ASK_HEALTH) return false
        val r = askResult ?: return true
        askResult = null
        val granted = try {
            PermissionController.createRequestPermissionResultContract().parseResult(resultCode, data)
        } catch (e: Exception) {
            emptySet()
        }
        r.success(granted.isNotEmpty())
        return true
    }

    private suspend fun read(days: Int): Map<String, Any> {
        val client = HealthConnectClient.getOrCreate(activity)
        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        val now = Instant.now()

        // Steps per day, oldest first, the last of them today.
        val steps = ArrayList<Long>()
        for (i in 6 downTo 0) {
            val start = today.minusDays(i.toLong()).atStartOfDay(zone).toInstant()
            val end = if (i == 0) now else today.minusDays(i.toLong() - 1).atStartOfDay(zone).toInstant()
            val agg = client.aggregate(AggregateRequest(setOf(StepsRecord.COUNT_TOTAL), TimeRangeFilter.between(start, end)))
            steps.add(agg[StepsRecord.COUNT_TOTAL] ?: 0L)
        }

        val from = now.minusSeconds(days * 86_400L)
        val sleeps = client.readRecords(ReadRecordsRequest(SleepSessionRecord::class, TimeRangeFilter.between(from, now)))
            .records.map { listOf(it.startTime.toEpochMilli(), it.endTime.toEpochMilli()) }
        val workouts = client.readRecords(ReadRecordsRequest(ExerciseSessionRecord::class, TimeRangeFilter.between(now.minusSeconds(7 * 86_400L), now)))
            .records.map { listOf(it.startTime.toEpochMilli(), it.endTime.toEpochMilli(), it.title ?: "") }
        return mapOf("steps" to steps, "sleeps" to sleeps, "workouts" to workouts)
    }

    companion object {
        const val ASK_HEALTH = 4713
    }
}
