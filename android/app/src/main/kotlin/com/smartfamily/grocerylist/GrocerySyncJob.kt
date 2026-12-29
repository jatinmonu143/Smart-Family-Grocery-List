package com.smartfamily.grocerylist

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** A network-constrained job for linked households only. No foreground service. */
class GrocerySyncJob : JobService() {
    private var worker: FlutterEngine? = null
    override fun onStartJob(params: JobParameters): Boolean {
        if (foreground) return false
        val engine = FlutterEngine(applicationContext)
        worker = engine
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.smartfamily.grocerylist/background")
            .setMethodCallHandler { call, result ->
                if (call.method == "finished") {
                    result.success(null)
                    if(worker === engine) {
                        jobFinished(params, false)
                        worker = null
                        mainExecutorCompat { engine.destroy() }
                    }
                } else result.notImplemented()
            }
        val path = io.flutter.FlutterInjector.instance().flutterLoader().findAppBundlePath()
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(path, "backgroundSync"))
        return true
    }
    private fun mainExecutorCompat(block: () -> Unit) {
        android.os.Handler(mainLooper).post { block() }
    }
    override fun onStopJob(params: JobParameters): Boolean {
        worker?.destroy()
        worker = null
        return true
    }
    companion object {
        private const val jobId = 9342
        var foreground = false
        fun configure(c: Context, enabled: Boolean) {
            val scheduler = c.getSystemService(JobScheduler::class.java)
            if (!enabled) {
                scheduler.cancel(jobId)
            } else if (scheduler.getPendingJob(jobId) == null) {
                scheduler.schedule(JobInfo.Builder(jobId,ComponentName(c,GrocerySyncJob::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPeriodic(30*60*1000L)
                    .setPersisted(true).build())
            }
        }
    }
}
