// FB Changed (20261215): the Android app id is Tempest Dashboard now. The old
// package line is kept, commented, for history.
// package com.tempestconsole.tempest_console
package com.tempestconsole.tempest_dashboard

// FB Changed (20261218): the update installer channel is added. It hands the
// checked APK to the Android system installer through a FileProvider. If the
// app may not install apps yet, it opens the system setting page for this app.
// The old import and class lines are kept, commented, for history.
// import io.flutter.embedding.android.FlutterActivity
//
// class MainActivity : FlutterActivity()
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "tempest_dashboard/updater"
    // FB Changed (20261228): the report needs the Android version number.
    // This channel answers the OS version request with Build.VERSION.RELEASE
    // and Build.VERSION.SDK_INT. This line is new.
    private val deviceChannelName = "tempest_dashboard/device"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "installApk") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.error("bad_path", "The update file path is missing.", null)
                    return@setMethodCallHandler
                }
                try {
                    val file = File(path)
                    if (!file.exists()) {
                        result.error("missing_file", "The update file is missing.", null)
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        )
                        startActivity(intent)
                        result.success("permission")
                        return@setMethodCallHandler
                    }
                    val uri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        file
                    )
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success("opened")
                } catch (error: Exception) {
                    result.error("install_failed", "The installer did not open.", null)
                }
            }
        // FB Changed (20261228): answer the OS version request for error
        // reports. The version string uses the official Android Build fields,
        // so it always includes the release number and the API level. These
        // lines are new.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "osVersion") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val release = Build.VERSION.RELEASE?.trim().orEmpty()
                    val name = if (release.isEmpty()) "Android" else "Android $release"
                    result.success("$name (API ${Build.VERSION.SDK_INT})")
                } catch (error: Exception) {
                    result.error(
                        "os_version_failed",
                        "Android version could not be read.",
                        null
                    )
                }
            }
    }
}
