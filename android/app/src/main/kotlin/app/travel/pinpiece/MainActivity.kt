package app.travel.pinpiece

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ContentUris
import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Environment
import android.content.Intent
import android.content.pm.PackageManager
import android.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.provider.MediaStore
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.StatFs
import android.provider.DocumentsContract
import android.util.Log
import android.util.Size
import android.view.WindowManager
import com.google.android.gms.auth.blockstore.Blockstore
import com.google.android.gms.auth.blockstore.DeleteBytesRequest
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest
import com.google.android.gms.auth.blockstore.StoreBytesData
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * SAF(Storage Access Framework) 채널.
 * - 폴더 지정 시 takePersistableUriPermission 으로 읽기/쓰기 권한을 영구 저장
 *   → 한 번 허용하면 앱 재시작 후에도 다시 묻지 않음.
 * - 지정 폴더 안 파일 나열/읽기/하위 폴더 생성/복사/이동을 DocumentsContract로 수행
 *   → scoped storage에서도 지정 폴더 안에 정리 폴더를 만들 수 있음.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "pinpiece/saf"
    private val pickFolderRequest = 4101
    private val mediaLocationRequest = 4102
    private val pickDestFolderRequest = 4103
    private val photoAccessRequest = 4104
    private val pickAnyFolderRequest = 4105
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickDest: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingPhotoPermission: MethodChannel.Result? = null
    private var pendingWritePermission: MethodChannel.Result? = null
    private val writeAccessRequest = 4107
    private var pendingPickAny: MethodChannel.Result? = null
    private val deleteRequestCode = 4106
    private var pendingDelete: MethodChannel.Result? = null
    private var pendingDeleteUris: List<Uri> = emptyList()
    private var pendingDeleteDone: MutableList<String> = mutableListOf()
    private var pendingDeleteLog: StringBuilder = StringBuilder()
    private var pendingDeleteRefused: Boolean = false
    // 동의 창 종류: 휴지통으로 보내기 / 휴지통에서 복원 (#40).
    private var pendingTrashRestore: Boolean = false
    private val io = Executors.newSingleThreadExecutor()

    // 앱이 앞에 있는지 (K-2). 삭제 동의 창은 앞에 있을 때만 띄우고,
    // 뒤에 있으면 돌아왔을 때(onResume) 띄운다.
    @Volatile
    private var activityResumed = false
    private var pendingConsentLaunch: (() -> Unit)? = null

    override fun onResume() {
        super.onResume()
        activityResumed = true
        val launch = pendingConsentLaunch
        pendingConsentLaunch = null
        launch?.invoke()
    }

    override fun onPause() {
        activityResumed = false
        super.onPause()
    }

    // 목적지 폴더 기존 파일 목록 캐시 (키: 컬렉션+relativePath).
    // 파일마다 폴더 전체를 다시 조회하면 수천 장 배치에서 느려진다.
    // 배치 중 우리가 넣은 파일은 캐시에 바로 반영하고, 외부 변경은
    // TTL(3분) 뒤 재조회로 따라잡는다. io 단일 스레드에서만 접근.
    private val folderCache =
        HashMap<String, Pair<Long, MutableMap<String, Pair<Uri, Long>>>>()
    private val folderCacheTtlMs = 180_000L

    // 네이티브 실패 로그 (앨범 조회 실패, 표지 삭제 거부 등).
    // Log.w로 남기고 Dart 개발자 메뉴 로그에도 표시할 수 있게 모아둔다.
    private val nativeLogs = mutableListOf<String>()

    private fun nativeLog(msg: String) {
        Log.w("PinPiece", msg)
        synchronized(nativeLogs) {
            nativeLogs.add(msg)
            while (nativeLogs.size > 100) nativeLogs.removeAt(0)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result -> handle(call, result) }
        // 무료 카운터를 앱 삭제/재설치 후에도 유지하기 위한 Block Store 채널.
        // Play 서비스가 없거나 백업이 꺼져 있으면 실패를 돌려주고
        // Dart 쪽이 로컬 저장으로 폴백한다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pinpiece/blockstore")
            .setMethodCallHandler { call, result -> handleBlockStore(call, result) }
    }

    private fun handleBlockStore(call: MethodCall, result: MethodChannel.Result) {
        try {
            val client = Blockstore.getClient(this)
            when (call.method) {
                "store" -> {
                    @Suppress("UNCHECKED_CAST")
                    val entries = call.argument<Map<String, String>>("entries")
                        ?: emptyMap()
                    if (entries.isEmpty()) {
                        result.success(null)
                        return
                    }
                    var remaining = entries.size
                    var firstError: Exception? = null
                    for ((key, value) in entries) {
                        val data = StoreBytesData.Builder()
                            .setBytes(value.toByteArray(Charsets.UTF_8))
                            .setKey(key)
                            .setShouldBackupToCloud(true)
                            .build()
                        client.storeBytes(data)
                            .addOnCompleteListener { task ->
                                if (!task.isSuccessful && firstError == null) {
                                    firstError = task.exception
                                }
                                remaining--
                                if (remaining == 0) {
                                    val e = firstError
                                    if (e == null) {
                                        result.success(null)
                                    } else {
                                        result.error("blockstore", e.message, null)
                                    }
                                }
                            }
                    }
                }
                "retrieve" -> {
                    val keys = call.argument<List<String>>("keys") ?: emptyList()
                    if (keys.isEmpty()) {
                        result.success(emptyMap<String, String>())
                        return
                    }
                    val request = RetrieveBytesRequest.Builder()
                        .setKeys(keys)
                        .build()
                    client.retrieveBytes(request)
                        .addOnSuccessListener { response ->
                            val out = mutableMapOf<String, String>()
                            for ((key, data) in response.blockstoreDataMap) {
                                out[key] = String(data.bytes, Charsets.UTF_8)
                            }
                            result.success(out)
                        }
                        .addOnFailureListener { e ->
                            result.error("blockstore", e.message, null)
                        }
                }
                "delete" -> {
                    val keys = call.argument<List<String>>("keys") ?: emptyList()
                    val request = DeleteBytesRequest.Builder()
                        .setKeys(keys)
                        .build()
                    client.deleteBytes(request)
                        .addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { e ->
                            result.error("blockstore", e.message, null)
                        }
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("blockstore", e.message, null)
        }
    }

    private fun prefs() = getSharedPreferences("pinpiece", MODE_PRIVATE)

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFolder" -> {
                pendingPick = result
                launchPickFolder(pickFolderRequest)
            }
            "savedFolder" -> result.success(savedFolderInfo())
            "pickDestFolder" -> {
                pendingPickDest = result
                launchPickFolder(pickDestFolderRequest)
            }
            "savedDestFolder" -> result.success(savedDestFolderInfo())
            "pickAnyFolder" -> {
                pendingPickAny = result
                launchPickFolder(pickAnyFolderRequest)
            }
            "listAllFiles" -> async(result) {
                listAllFiles(Uri.parse(call.argument<String>("treeUri")))
            }
            "hasMediaLocation" -> result.success(hasMediaLocation())
            "ensureMediaLocation" -> ensureMediaLocation(result)
            "hasPhotoAccess" -> result.success(hasPhotoAccess())
            "photoAccessLevel" -> result.success(photoAccessLevel())
            "ensurePhotoAccess" -> ensurePhotoAccess(
                result, call.argument<Boolean>("force") == true
            )
            "ensureWriteAccess" -> ensureWriteAccess(
                result, call.argument<String>("purpose") ?: "galleryWrite"
            )
            "sdkInt" -> result.success(Build.VERSION.SDK_INT)
            // 정리 중에만 화면 켜 두기 (K-2). Dart가 시작/종료에 호출한다.
            "keepScreenOn" -> {
                val on = call.argument<Boolean>("on") == true
                runOnUiThread {
                    if (on) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
                result.success(true)
            }
            // 개인정보처리방침 등 외부 링크 열기 (#38 S-1 자리).
            "openUrl" -> {
                val url = call.argument<String>("url") ?: ""
                val ok = try {
                    startActivity(
                        Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                    true
                } catch (_: Exception) {
                    false
                }
                result.success(ok)
            }
            "deleteCoverInMediaStore" -> async(result) {
                deleteCoverInMediaStore(call.argument<String>("relativePath")!!)
            }
            "deleteCoverInDir" -> async(result) {
                deleteCoverInDir(Uri.parse(call.argument<String>("destDirUri")))
            }
            // 복구 후 빈 폴더 정리: 표지만 남았을 때만 표지를 지운다.
            "cleanupOrganizedFolder" -> async(result) {
                cleanupOrganizedFolder(call.argument<String>("relativePath")!!)
            }
            "cleanupSafFolder" -> async(result) {
                cleanupSafFolder(
                    Uri.parse(call.argument<String>("treeUri")),
                    call.argument<List<String>>("segments") ?: emptyList()
                )
            }
            "listAlbums" -> async(result) { listAlbums() }
            // 정리 폴더(Pictures/PinPiece/...) 스캔: 지도 앨범 누적 복원용.
            "listOrganizedMedia" -> async(result) { listOrganizedMedia() }
            "nativeLogs" -> result.success(
                synchronized(nativeLogs) { nativeLogs.toList() }
            )
            // 정리 배치 시작 시 폴더 목록 캐시를 비워, 배치 밖에서 바뀐
            // 목적지 폴더 상태를 오래된 캐시로 판단하지 않게 한다.
            // 배치 안에서는 캐시를 재사용한다.
            "clearFolderCache" -> async(result) {
                folderCache.clear()
                true
            }
            "replaceCoverInMediaStore" -> async(result) {
                replaceCoverInMediaStore(
                    call.argument<String>("src")!!,
                    call.argument<String>("relativePath")!!,
                    call.argument<String>("name")!!,
                    (call.argument<Number>("takenMs"))?.toLong() ?: 0L
                )
            }
            "replaceCoverInDir" -> async(result) {
                replaceCoverInDir(
                    call.argument<String>("src")!!,
                    Uri.parse(call.argument<String>("destDirUri")),
                    call.argument<String>("name")!!
                )
            }
            "listAlbumPhotos" -> async(result) {
                listAlbumPhotos(
                    call.argument<List<String>>("albumIds") ?: emptyList(),
                    (call.argument<Number>("fromMs"))?.toLong(),
                    (call.argument<Number>("toMsExclusive"))?.toLong(),
                    (call.argument<Number>("limit"))?.toInt() ?: 3000
                )
            }
            "deleteOriginal" -> async(result) {
                deleteOriginal(call.argument<String>("uri"))
            }
            "deleteOriginals" -> deleteOriginals(
                call.argument<List<String>>("uris") ?: emptyList(), result
            )
            // 되돌리기 (#40): 휴지통 원본 복원 동의 창.
            "restoreOriginals" -> restoreOriginals(
                call.argument<List<String>>("uris") ?: emptyList(), result
            )
            // 되돌리기 기록 폴더 (자동 백업 제외) + 설치 식별.
            "journalDir" -> result.success(
                java.io.File(noBackupFilesDir, "organize_journal")
                    .apply { mkdirs() }.absolutePath
            )
            "appInstallInfo" -> result.success(
                mapOf(
                    "pkg" to packageName,
                    "installTime" to try {
                        packageManager.getPackageInfo(packageName, 0)
                            .firstInstallTime
                    } catch (_: Exception) {
                        0L
                    },
                    "sdk" to Build.VERSION.SDK_INT
                )
            )
            // 파일 확인 (되돌리기 전 ID·크기·수정일·휴지통 여부).
            "mediaInfo" -> async(result) {
                mediaInfo(Uri.parse(call.argument<String>("uri")))
            }
            "hashUri" -> async(result) {
                val h = hashUri(Uri.parse(call.argument<String>("uri")))
                if (h == null) null else mapOf("size" to h.first, "sha256" to h.second)
            }
            // 앱 소유 복사본을 동의 없이 휴지통으로 (되돌리기의 되돌리기 가능).
            "trashOwn" -> async(result) {
                trashOwn(Uri.parse(call.argument<String>("uri")))
            }
            // SAF 빈 폴더만 삭제 (자식 0개 확인 후).
            "deleteDirIfEmpty" -> async(result) {
                deleteDirIfEmpty(
                    Uri.parse(call.argument<String>("treeUri")),
                    call.argument<List<String>>("segments") ?: emptyList()
                )
            }
            "readExif" -> async(result) {
                val uriStr = call.argument<String>("uri")
                val pathStr = call.argument<String>("path")
                if (call.argument<Boolean>("isVideo") == true) {
                    readVideoMeta(
                        uriStr?.let { Uri.parse(it) }, pathStr
                    )
                } else if (!pathStr.isNullOrEmpty()) {
                    // 사진 선택기 사본 파일 경로 (K-5). HEIC GPS도 읽는다.
                    readExifFile(pathStr)
                } else {
                    readExif(Uri.parse(uriStr))
                }
            }
            "copyToFile" -> async(result) {
                copyToFile(
                    call.argument<String>("src")!!,
                    call.argument<String>("destPath")!!
                )
            }
            "openMedia" -> async(result) {
                openMedia(
                    call.argument<String>("uri"),
                    call.argument<String>("path"),
                    call.argument<String>("name") ?: ""
                )
            }
            "listPhotos" -> async(result) {
                listPhotos(
                    Uri.parse(call.argument<String>("treeUri")),
                    (call.argument<Number>("fromMs"))?.toLong(),
                    (call.argument<Number>("toMsExclusive"))?.toLong(),
                    (call.argument<Number>("limit"))?.toInt() ?: 10000
                )
            }
            "readHead" -> async(result) {
                readHead(Uri.parse(call.argument<String>("uri")), call.argument<Int>("maxBytes") ?: 524288)
            }
            "thumbnail" -> async(result) {
                thumbnail(
                    call.argument<String>("uri")?.let { Uri.parse(it) },
                    call.argument<String>("path"),
                    call.argument<Int>("size") ?: 480
                )
            }
            "ensureDir" -> async(result) {
                ensureDir(
                    Uri.parse(call.argument<String>("treeUri")),
                    call.argument<List<String>>("segments") ?: emptyList()
                ).toString()
            }
            "copyTo" -> async(result) {
                copyTo(
                    call.argument<String>("src")!!,
                    Uri.parse(call.argument<String>("destDirUri")),
                    call.argument<String>("name")!!
                )
            }
            "copyToMediaStore" -> async(result) {
                copyToMediaStore(
                    call.argument<String>("src")!!,
                    call.argument<String>("relativePath")!!,
                    call.argument<String>("name")!!,
                    call.argument<Boolean>("isVideo") == true,
                    (call.argument<Number>("takenMs"))?.toLong() ?: 0L
                )
            }
            "availableBytes" -> async(result) {
                val path = call.argument<String>("path") ?: filesDir.path
                try {
                    StatFs(path).availableBytes
                } catch (_: Exception) {
                    null
                }
            }
            "moveTo" -> async(result) {
                moveTo(
                    call.argument<String>("src")!!,
                    Uri.parse(call.argument<String>("treeUri")),
                    Uri.parse(call.argument<String>("destDirUri")),
                    call.argument<String>("name")!!
                ).toString()
            }
            else -> result.notImplemented()
        }
    }

    private fun launchPickFolder(requestCode: Int) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
        }
        startActivityForResult(intent, requestCode)
    }

    private fun async(result: MethodChannel.Result, block: () -> Any?) {
        io.execute {
            try {
                val value = block()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("SAF_ERROR", e.message ?: e.toString(), null) }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == deleteRequestCode) {
            val result = pendingDelete ?: return
            pendingDelete = null
            val uris = pendingDeleteUris
            val done = pendingDeleteDone
            val log = pendingDeleteLog
            val restore = pendingTrashRestore
            pendingDeleteUris = emptyList()
            pendingTrashRestore = false
            io.execute {
                val trashed = mutableListOf<String>()
                if (resultCode == Activity.RESULT_OK) {
                    if (restore) {
                        // 휴지통 복원 동의: 일반 조회에 다시 보이면 복원 완료.
                        for (uri in uris) {
                            if (exists(uri)) {
                                done.add(uri.toString())
                            } else {
                                log.append("\n복원 후에도 안 보임: $uri")
                            }
                        }
                    } else {
                        // createTrashRequest는 동의 시 시스템이 휴지통으로 보낸다.
                        // 휴지통 항목은 일반 조회에 안 보이므로 exists=false가
                        // 곧 이동 완료다. 남아 있으면 직접 삭제를 한 번 더 시도.
                        for (uri in uris) {
                            val inTrash = isTrashed(uri)
                            val removed = !exists(uri) || try {
                                tryDelete(uri, log)
                            } catch (e: SecurityException) {
                                log.append("\n동의 후 삭제 예외: ${e.message}")
                                false
                            }
                            if (removed) {
                                done.add(uri.toString())
                                // 되돌리기 기록용: 휴지통으로 간 것과 영구 삭제 구분.
                                if (inTrash || Build.VERSION.SDK_INT >= 30) {
                                    trashed.add(uri.toString())
                                }
                            } else {
                                log.append("\n동의 후에도 남음: $uri")
                            }
                        }
                    }
                } else {
                    pendingDeleteRefused = true
                    log.append("\n사용자가 동의를 취소함 (resultCode=$resultCode)")
                }
                runOnUiThread {
                    result.success(
                        mapOf(
                            "deleted" to done,
                            "restored" to if (restore) done else emptyList(),
                            "trashed" to trashed,
                            "log" to log.toString(),
                            "consentRefused" to pendingDeleteRefused,
                            "sdk" to Build.VERSION.SDK_INT
                        )
                    )
                }
            }
            return
        }
        if (requestCode == pickAnyFolderRequest) {
            val anyResult = pendingPickAny ?: return
            pendingPickAny = null
            val anyUri = data?.data
            if (resultCode != Activity.RESULT_OK || anyUri == null) {
                anyResult.success(null)
                return
            }
            try {
                contentResolver.takePersistableUriPermission(
                    anyUri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: SecurityException) {
            }
            anyResult.success(
                mapOf(
                    "treeUri" to anyUri.toString(),
                    "name" to (docName(treeDocUri(anyUri)) ?: "지정 폴더")
                )
            )
            return
        }
        val isDest = when (requestCode) {
            pickFolderRequest -> false
            pickDestFolderRequest -> true
            else -> return
        }
        val result = (if (isDest) pendingPickDest else pendingPick) ?: return
        if (isDest) pendingPickDest = null else pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        // 핵심: 영구 권한 저장 → 다음부터 권한 창이 다시 뜨지 않음
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
        } catch (_: SecurityException) {
        }
        val name = docName(treeDocUri(uri)) ?: "지정 폴더"
        if (isDest) {
            prefs().edit()
                .putString("destTreeUri", uri.toString())
                .putString("destTreeName", name)
                .apply()
        } else {
            prefs().edit().putString("treeUri", uri.toString()).putString("treeName", name).apply()
        }
        result.success(mapOf("treeUri" to uri.toString(), "name" to name))
    }


    /**
     * Android 10+는 ACCESS_MEDIA_LOCATION 권한이 없으면 사진 EXIF의 GPS를
     * 가려서(redacted) 전달합니다. 그래서 위치가 전부 "위치 없음"으로 보였습니다.
     */
    private fun hasMediaLocation(): Boolean {
        if (Build.VERSION.SDK_INT < 29) return true
        return checkSelfPermission(Manifest.permission.ACCESS_MEDIA_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun ensureMediaLocation(result: MethodChannel.Result) {
        if (hasMediaLocation()) {
            result.success(true)
            return
        }
        pendingPermission = result
        requestPermissions(
            arrayOf(Manifest.permission.ACCESS_MEDIA_LOCATION), mediaLocationRequest
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.any { it == PackageManager.PERMISSION_GRANTED }
        when (requestCode) {
            mediaLocationRequest -> {
                pendingPermission?.success(granted)
                pendingPermission = null
            }
            photoAccessRequest -> {
                // 일부 사진만 허용(READ_MEDIA_VISUAL_USER_SELECTED)도 접근 가능으로 본다.
                // 요청한 권한이 거부돼도 부분 허용이 켜졌으면 성공이다.
                pendingPhotoPermission?.success(granted || hasPhotoAccess())
                pendingPhotoPermission = null
            }
            writeAccessRequest -> {
                pendingWritePermission?.success(granted)
                pendingWritePermission = null
            }
        }
    }

    /**
     * 앨범(MediaStore) 사진·영상 접근 권한.
     * API 33+ READ_MEDIA_IMAGES + READ_MEDIA_VIDEO, 이하 READ_EXTERNAL_STORAGE.
     * 둘 중 하나만 허용해도 허용된 쪽만 불러온다.
     */
    /** Android 14+ 부분 접근: 고른 사진만 보이는 상태. */
    private fun hasPartialMediaAccess(): Boolean {
        if (Build.VERSION.SDK_INT < 34) return false
        return checkSelfPermission(
            Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasMediaAccess(video: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < 23) return true
        val permission = if (Build.VERSION.SDK_INT >= 33) {
            if (video) Manifest.permission.READ_MEDIA_VIDEO
            else Manifest.permission.READ_MEDIA_IMAGES
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            return true
        }
        // 부분 접근이면 고른 사진·영상이 MediaStore 조회에 나타난다.
        return hasPartialMediaAccess()
    }

    private fun hasPhotoAccess(): Boolean =
        hasMediaAccess(false) || hasMediaAccess(true)

    /** "full" | "partial" | "none" — Dart 안내 문구용. */
    private fun photoAccessLevel(): String {
        val full = if (Build.VERSION.SDK_INT >= 33) {
            checkSelfPermission(Manifest.permission.READ_MEDIA_IMAGES) ==
                PackageManager.PERMISSION_GRANTED &&
                checkSelfPermission(Manifest.permission.READ_MEDIA_VIDEO) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            hasMediaAccess(false)
        }
        return when {
            full -> "full"
            hasPartialMediaAccess() -> "partial"
            hasPhotoAccess() -> "partial"
            else -> "none"
        }
    }

    private fun ensurePhotoAccess(result: MethodChannel.Result, force: Boolean) {
        // force는 부분 접근 상태에서 사진을 더 고르게 다시 띄울 때 쓴다.
        if (!force && hasMediaAccess(false) && hasMediaAccess(true)) {
            result.success(true)
            return
        }
        // ensureMediaLocation과 동시에 호출되지 않으며, 별도 request code/pending으로 분리됨
        pendingPhotoPermission = result
        val permissions = if (Build.VERSION.SDK_INT >= 34) {
            // Android 14+: 부분 접근 권한도 함께 요청해야 시스템 창에
            // "사진 일부만 허용" 선택지가 제대로 나온다.
            arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
            )
        } else if (Build.VERSION.SDK_INT >= 33) {
            arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.READ_MEDIA_VIDEO
            )
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        requestPermissions(permissions, photoAccessRequest)
    }

    /**
     * WRITE_EXTERNAL_STORAGE 런타임 권한 확인·요청.
     * - galleryWrite: Android 9(API 28) 이하에서 공용 Pictures/PinPiece에
     *   쓰려면 필요하다. Android 10+는 MediaStore RELATIVE_PATH로 권한
     *   없이 쓴다.
     * - legacyDelete: Android 10(API 29) 이동 모드 원본 직접 삭제용 (K-3).
     *   requestLegacyExternalStorage + 이 권한이 있어야 다른 앱 소유
     *   미디어를 동의 창 없이 지울 수 있다. API 29가 아니면 불필요.
     * minSdk를 29로 올리면 Android 9 이하 기기가 통째로 제외되므로,
     * 권한 요청으로 구형 기기를 계속 지원한다.
     */
    private fun ensureWriteAccess(result: MethodChannel.Result, purpose: String) {
        val needed = when (purpose) {
            "legacyDelete" -> Build.VERSION.SDK_INT == 29
            else -> Build.VERSION.SDK_INT <= 28
        }
        if (!needed) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingWritePermission = result
        requestPermissions(
            arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
            writeAccessRequest
        )
    }

    /**
     * MediaStore 사진+영상 전체를 BUCKET(앨범)별로 그룹핑.
     * coverUri/latest는 앨범 내 가장 최근(DATE_TAKEN, 없으면 DATE_MODIFIED) 항목 기준.
     * 권한이 없는 쪽(사진/영상)은 건너뛴다.
     */
    private fun listAlbums(): List<Map<String, Any?>> {
        class Album(
            val id: String,
            var name: String,
            var count: Int = 0,
            var videoCount: Int = 0,
            var coverUri: String = "",
            var latest: Long = 0L,
            var relativePath: String = ""
        )
        val albums = LinkedHashMap<String, Album>()

        fun scan(video: Boolean) {
            if (!hasMediaAccess(video)) return
            val base = if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val cols = arrayOf(
                MediaStore.MediaColumns._ID,
                MediaStore.MediaColumns.BUCKET_ID,
                MediaStore.MediaColumns.BUCKET_DISPLAY_NAME,
                MediaStore.MediaColumns.DATE_TAKEN,
                MediaStore.MediaColumns.DATE_MODIFIED
            )
            // RELATIVE_PATH는 API 29+ 컬럼이라 구형에서는 조회에서 뺀다.
            val queryCols = if (Build.VERSION.SDK_INT >= 29) {
                cols + MediaStore.MediaColumns.RELATIVE_PATH
            } else {
                cols
            }
            try {
                contentResolver.query(base, queryCols, null, null, null)?.use { c ->
                    val idIdx = c.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
                    val bucketIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.BUCKET_ID)
                    // 주의: 조회 컬럼(cols)에 없는 컬럼을 getColumnIndexOrThrow로
                    // 읽으면 IllegalArgumentException으로 앨범 목록 전체가 죽는다.
                    // (0.5.18까지 SIZE를 읽다 크래시 가능했던 부분)
                    val nameIdx = c.getColumnIndexOrThrow(
                        MediaStore.MediaColumns.BUCKET_DISPLAY_NAME
                    )
                    val takenIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_TAKEN)
                    val modifiedIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_MODIFIED)
                    // 조회에 없을 수 있어 OrThrow가 아닌 getColumnIndex 사용
                    val relIdx =
                        c.getColumnIndex(MediaStore.MediaColumns.RELATIVE_PATH)
                    while (c.moveToNext()) {
                        val bucketId =
                            if (c.isNull(bucketIdx)) "" else c.getLong(bucketIdx).toString()
                        val itemId = c.getLong(idIdx)
                        val taken = if (c.isNull(takenIdx)) 0L else c.getLong(takenIdx)
                        // DATE_MODIFIED는 초 단위 → ms로 변환
                        val modifiedMs =
                            if (c.isNull(modifiedIdx)) 0L else c.getLong(modifiedIdx) * 1000L
                        val ts = if (taken > 0L) taken else modifiedMs
                        val album = albums.getOrPut(bucketId) {
                            Album(id = bucketId, name = c.getString(nameIdx) ?: "")
                        }
                        album.count++
                        if (video) album.videoCount++
                        if (album.name.isEmpty()) album.name = c.getString(nameIdx) ?: ""
                        if (relIdx >= 0 && !c.isNull(relIdx)) {
                            val rel = c.getString(relIdx) ?: ""
                            // 정리 폴더(Pictures/PinPiece/...)면 그 경로를 우선 기록해
                            // 앨범 이름과 무관하게 정리된 앨범으로 알아본다.
                            if (album.relativePath.isEmpty() ||
                                rel.startsWith("Pictures/PinPiece")
                            ) {
                                album.relativePath = rel
                            }
                        }
                        if (ts >= album.latest) {
                            album.latest = ts
                            album.coverUri =
                                ContentUris.withAppendedId(base, itemId).toString()
                        }
                    }
                }
            } catch (e: Exception) {
                // 권한 거부·제조사별 MediaStore 차이로 한쪽 조회가 실패해도
                // 앨범 목록 전체가 죽지 않게 한다. 대신 원인을 로그에 남긴다.
                nativeLog(
                    "listAlbums ${if (video) "영상" else "사진"} 조회 실패: " +
                        "${e.javaClass.simpleName} ${e.message}"
                )
            }
        }
        scan(false)
        scan(true)
        return albums.values
            .sortedByDescending { it.count }
            .map { album ->
                mapOf<String, Any?>(
                    "id" to album.id,
                    "name" to album.name,
                    "count" to album.count,
                    "videoCount" to album.videoCount,
                    "coverUri" to album.coverUri,
                    "latest" to album.latest,
                    "relativePath" to album.relativePath
                )
            }
    }

    /**
     * 정리 폴더(Pictures/PinPiece/...) 안 사진+영상 전체 목록.
     * 지도 앨범이 마지막 정리분만 보여 주던 문제를 고치기 위해, 앱 시작
     * 시 기존 정리 결과를 스캔해 누적 라이브러리로 복원한다.
     * 반환 항목: uri, name, rel(RELATIVE_PATH), taken(ms), modified(ms),
     * size, isVideo, duration(영상).
     */
    private fun listOrganizedMedia(): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        fun scan(video: Boolean) {
            if (!hasMediaAccess(video)) return
            val base = if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val cols = mutableListOf(
                MediaStore.MediaColumns._ID,
                MediaStore.MediaColumns.DISPLAY_NAME,
                MediaStore.MediaColumns.DATE_TAKEN,
                MediaStore.MediaColumns.DATE_MODIFIED,
                MediaStore.MediaColumns.SIZE
            )
            if (video) cols.add(MediaStore.Video.Media.DURATION)
            // RELATIVE_PATH는 API 29+ 컬럼. 구형은 DATA 경로로 거른다.
            val selection: String
            val args: Array<String>
            if (Build.VERSION.SDK_INT >= 29) {
                cols.add(MediaStore.MediaColumns.RELATIVE_PATH)
                selection = "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?"
                args = arrayOf("Pictures/PinPiece/%")
            } else {
                @Suppress("DEPRECATION")
                cols.add(MediaStore.MediaColumns.DATA)
                selection = "${MediaStore.MediaColumns.DATA} LIKE ?"
                args = arrayOf("%/Pictures/PinPiece/%")
            }
            try {
                contentResolver.query(
                    base, cols.toTypedArray(), selection, args, null
                )?.use { c ->
                    val idIdx = c.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
                    val nameIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
                    val takenIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_TAKEN)
                    val modifiedIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_MODIFIED)
                    val sizeIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
                    val relIdx =
                        c.getColumnIndex(MediaStore.MediaColumns.RELATIVE_PATH)
                    @Suppress("DEPRECATION")
                    val dataIdx = c.getColumnIndex(MediaStore.MediaColumns.DATA)
                    val durationIdx =
                        if (video) c.getColumnIndex(MediaStore.Video.Media.DURATION)
                        else -1
                    while (c.moveToNext()) {
                        val name = c.getString(nameIdx) ?: continue
                        var rel = if (relIdx >= 0 && !c.isNull(relIdx)) {
                            c.getString(relIdx) ?: ""
                        } else ""
                        if (rel.isEmpty() && dataIdx >= 0 && !c.isNull(dataIdx)) {
                            val data = c.getString(dataIdx) ?: ""
                            val marker = "/Pictures/PinPiece/"
                            val at = data.indexOf(marker)
                            if (at >= 0) {
                                rel = data.substring(at + 1)
                                    .substringBeforeLast('/', "")
                            }
                        }
                        out.add(
                            mapOf<String, Any?>(
                                "uri" to ContentUris.withAppendedId(
                                    base, c.getLong(idIdx)
                                ).toString(),
                                "name" to name,
                                "rel" to rel.trimEnd('/'),
                                "taken" to if (c.isNull(takenIdx)) 0L
                                else c.getLong(takenIdx),
                                "modified" to if (c.isNull(modifiedIdx)) 0L
                                else c.getLong(modifiedIdx) * 1000L,
                                "size" to if (c.isNull(sizeIdx)) 0L
                                else c.getLong(sizeIdx),
                                "isVideo" to video,
                                "duration" to if (durationIdx >= 0 &&
                                    !c.isNull(durationIdx)
                                ) c.getLong(durationIdx) else 0L
                            )
                        )
                    }
                }
            } catch (e: Exception) {
                nativeLog(
                    "listOrganizedMedia ${if (video) "영상" else "사진"} 조회 실패: " +
                        "${e.javaClass.simpleName} ${e.message}"
                )
            }
        }
        scan(false)
        scan(true)
        return out
    }

    /**
     * 선택한 앨범들의 사진+영상 목록. 촬영일 내림차순, 최대 [limit]개.
     * [fromMs]/[toMsExclusive]가 있으면 기간을 쿼리 조건으로 넘겨 그
     * 기간 안에서만 읽는다 (K-1: 사진이 많아도 오래된 여행이 최근
     * 상한에 밀려 조용히 빠지지 않게). DATE_TAKEN이 없는 항목은
     * DATE_MODIFIED(초)로 기간을 본다.
     * 반환: {photos, total(기간 안 전체 수), truncated, limit}.
     * taken은 DATE_TAKEN(ms), 없으면 0. modified는 DATE_MODIFIED를 ms로 변환.
     * 영상은 isVideo=true, duration(재생 시간 ms) 포함.
     */
    private fun listAlbumPhotos(
        albumIds: List<String>,
        fromMs: Long?,
        toMsExclusive: Long?,
        limit: Int
    ): Map<String, Any?> {
        if (albumIds.isEmpty()) {
            return mapOf(
                "photos" to emptyList<Map<String, Any?>>(),
                "total" to 0, "truncated" to false, "limit" to limit
            )
        }
        val out = mutableListOf<Map<String, Any?>>()

        fun scan(video: Boolean) {
            if (!hasMediaAccess(video)) return
            val base = if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val cols = mutableListOf(
                MediaStore.MediaColumns._ID,
                MediaStore.MediaColumns.DISPLAY_NAME,
                MediaStore.MediaColumns.DATE_MODIFIED,
                MediaStore.MediaColumns.DATE_TAKEN,
                MediaStore.MediaColumns.BUCKET_ID,
                MediaStore.MediaColumns.SIZE
            )
            if (video) cols.add(MediaStore.Video.Media.DURATION)
            val placeholders = albumIds.joinToString(",") { "?" }
            val args = albumIds.toMutableList()
            var selection = "${MediaStore.MediaColumns.BUCKET_ID} IN ($placeholders)"
            if (fromMs != null && toMsExclusive != null) {
                // DATE_TAKEN은 ms, DATE_MODIFIED는 초 단위.
                selection += " AND ((" +
                    "${MediaStore.MediaColumns.DATE_TAKEN} >= ? AND " +
                    "${MediaStore.MediaColumns.DATE_TAKEN} < ?) OR ((" +
                    "${MediaStore.MediaColumns.DATE_TAKEN} IS NULL OR " +
                    "${MediaStore.MediaColumns.DATE_TAKEN} <= 0) AND " +
                    "${MediaStore.MediaColumns.DATE_MODIFIED} >= ? AND " +
                    "${MediaStore.MediaColumns.DATE_MODIFIED} < ?))"
                args.add(fromMs.toString())
                args.add(toMsExclusive.toString())
                args.add((fromMs / 1000).toString())
                args.add(((toMsExclusive + 999) / 1000).toString())
            }
            try {
                contentResolver.query(
                    base, cols.toTypedArray(), selection,
                    args.toTypedArray(), null
                )?.use { c ->
                    val idIdx = c.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
                    val nameIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
                    val modifiedIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_MODIFIED)
                    val takenIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_TAKEN)
                    val bucketIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.BUCKET_ID)
                    val sizeIdx =
                        c.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
                    val durationIdx = if (video) {
                        c.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
                    } else -1
                    while (c.moveToNext()) {
                        val itemId = c.getLong(idIdx)
                        out.add(
                            mapOf<String, Any?>(
                                "uri" to ContentUris.withAppendedId(base, itemId)
                                    .toString(),
                                "name" to (c.getString(nameIdx) ?: ""),
                                "modified" to
                                    if (c.isNull(modifiedIdx)) 0L
                                    else c.getLong(modifiedIdx) * 1000L,
                                "taken" to
                                    if (c.isNull(takenIdx)) 0L else c.getLong(takenIdx),
                                "albumId" to
                                    if (c.isNull(bucketIdx)) ""
                                    else c.getLong(bucketIdx).toString(),
                                "size" to
                                    if (c.isNull(sizeIdx)) 0L else c.getLong(sizeIdx),
                                "isVideo" to video,
                                "duration" to
                                    if (durationIdx >= 0 && !c.isNull(durationIdx)) {
                                        c.getLong(durationIdx)
                                    } else 0L
                            )
                        )
                    }
                }
            } catch (e: Exception) {
                // 권한 거부·제조사별 MediaStore 차이로 한쪽 조회가 실패해도
                // 앨범 목록 전체가 죽지 않게 한다. 대신 원인을 로그에 남긴다.
                nativeLog(
                    "listAlbumPhotos ${if (video) "영상" else "사진"} 조회 실패: " +
                        "${e.javaClass.simpleName} ${e.message}"
                )
            }
        }
        scan(false)
        scan(true)
        fun sortKey(m: Map<String, Any?>): Long {
            val taken = (m["taken"] as? Number)?.toLong() ?: 0L
            val modified = (m["modified"] as? Number)?.toLong() ?: 0L
            return if (taken > 0L) taken else modified
        }
        val sorted = out.sortedByDescending { sortKey(it) }
        val page = sorted.take(limit)
        return mapOf(
            "photos" to page,
            "total" to sorted.size,
            "truncated" to (sorted.size > page.size),
            "limit" to limit
        )
    }

    private fun exists(uri: Uri): Boolean = try {
        contentResolver.query(uri, arrayOf(MediaStore.MediaColumns._ID), null, null, null)
            ?.use { it.moveToFirst() } ?: false
    } catch (_: Exception) {
        false
    }

    /** SAF 문서 URI는 DocumentsContract로, MediaStore URI는 resolver로 삭제. */
    private fun tryDelete(uri: Uri, log: StringBuilder? = null): Boolean {
        return try {
            if (DocumentsContract.isDocumentUri(this, uri)) {
                DocumentsContract.deleteDocument(contentResolver, uri)
            } else {
                contentResolver.delete(uri, null, null) > 0
            }
        } catch (e: SecurityException) {
            // 동의 필요 여부는 호출자가 판단하게 그대로 던진다
            throw e
        } catch (e: Exception) {
            log?.append("\n삭제 예외 $uri: ${e.javaClass.simpleName} ${e.message}")
            false
        }
    }

    /**
     * 원본 일괄 삭제 (이동 모드에서 복사·해시 검증 후에만 호출).
     * - 직접 삭제가 되는 것(앱 소유·SAF·Android 10 레거시 권한)은 바로 지운다.
     * - Android 11+ 다른 앱 소유 미디어는 createTrashRequest로 시스템
     *   동의 창을 띄워 휴지통으로 보낸다 (K-6: 영구 삭제가 아니라 30일
     *   안에 갤러리 휴지통에서 복원 가능. 복사본 검증 뒤에만 부르므로
     *   안전성은 기존과 같고, 되살리면 중복이 돌아올 수 있다).
     *   Dart가 500장씩 나눠 호출한다 (K-4 바인더 한도 회피).
     * - Android 10은 동의 한 번이 한 장만 허락하므로, 여러 장이 남으면
     *   동의 창을 반복해 띄우지 않고 남긴 채 이유를 로그·결과로 알린다
     *   (K-3 대안). 한 장만 남으면 그 한 장 동의를 띄운다.
     * - 동의 창은 앱이 앞에 있을 때만 띄우고, 뒤에 있으면 복귀 때 띄운다 (K-2).
     * 결과와 로그를 Dart로 돌려줘 개발자 모드에서 복사할 수 있게 한다.
     */
    private fun deleteOriginals(uriStrs: List<String>, result: MethodChannel.Result) {
        io.execute {
            val done = mutableListOf<String>()
            val needConsent = mutableListOf<Uri>()
            var recoverable: RecoverableSecurityException? = null
            val log = StringBuilder(
                "sdk=${Build.VERSION.SDK_INT} 대상=${uriStrs.size}개"
            )
            for (str in uriStrs) {
                val uri = Uri.parse(str)
                try {
                    if (tryDelete(uri)) {
                        done.add(str)
                    } else {
                        needConsent.add(uri)
                        log.append("\n직접 삭제 0건: $str")
                    }
                } catch (e: RecoverableSecurityException) {
                    recoverable = e
                    needConsent.add(uri)
                    log.append("\n동의 필요: ${e.message}")
                } catch (e: SecurityException) {
                    needConsent.add(uri)
                    log.append("\nSecurityException: ${e.message}")
                }
            }
            fun finish() {
                runOnUiThread {
                    result.success(
                        mapOf(
                            "deleted" to done,
                            "log" to log.toString(),
                            "consentRefused" to false,
                            "trashed" to emptyList<String>(),
                            "sdk" to Build.VERSION.SDK_INT
                        )
                    )
                }
            }
            if (needConsent.isEmpty() || Build.VERSION.SDK_INT < 29) {
                finish()
                return@execute
            }
            if (Build.VERSION.SDK_INT == 29 && needConsent.size > 1) {
                // Android 10: 장마다 동의 창을 띄우는 대신 남기고 안내한다.
                log.append(
                    "\nAndroid 10 일괄 동의 불가: ${needConsent.size}장 남김 " +
                        "(레거시 권한으로 직접 삭제되지 않음)"
                )
                finish()
                return@execute
            }
            runOnUiThread {
                val launch = {
                    try {
                        val sender = if (Build.VERSION.SDK_INT >= 30) {
                            MediaStore.createTrashRequest(
                                contentResolver, needConsent, true
                            ).intentSender
                        } else {
                            recoverable?.userAction?.actionIntent?.intentSender
                                ?: throw IllegalStateException("동의 인텐트 없음")
                        }
                        pendingDelete = result
                        pendingDeleteRefused = false
                        pendingTrashRestore = false
                        pendingDeleteUris = needConsent
                        pendingDeleteDone = done
                        pendingDeleteLog = log
                        startIntentSenderForResult(
                            sender, deleteRequestCode, null, 0, 0, 0
                        )
                    } catch (e: Exception) {
                        log.append(
                            "\n동의 창 실패: ${e.javaClass.simpleName} ${e.message}"
                        )
                        result.success(
                            mapOf(
                                "deleted" to done,
                                "log" to log.toString(),
                                "consentRefused" to false,
                                "trashed" to emptyList<String>(),
                                "sdk" to Build.VERSION.SDK_INT
                            )
                        )
                    }
                }
                if (activityResumed) {
                    launch()
                } else {
                    // 앱이 뒤에 있으면 동의 창이 뜨지 않거나 실패할 수 있어
                    // 돌아왔을 때(onResume) 띄운다 (K-2).
                    log.append("\n앱이 뒤에 있어 삭제 동의를 복귀 때 띄움")
                    pendingConsentLaunch = launch
                }
            }
        }
    }

    private fun deleteOriginal(uriStr: String?): Boolean {
        if (uriStr.isNullOrEmpty()) return false
        return try {
            tryDelete(Uri.parse(uriStr))
        } catch (_: SecurityException) {
            false
        }
    }

    /**
     * 휴지통 원본 복원 (되돌리기 #40). createTrashRequest(uris, false)
     * 동의 창을 띄우고, 복원된 URI 목록을 돌려준다. Dart가 500장씩 나눠
     * 호출한다. 앱이 뒤에 있으면 복귀 때 띄운다 (K-2와 같은 규칙).
     */
    private fun restoreOriginals(uriStrs: List<String>, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 30 || uriStrs.isEmpty()) {
            result.success(
                mapOf(
                    "restored" to emptyList<String>(),
                    "log" to "sdk=${Build.VERSION.SDK_INT} 복원 대상=${uriStrs.size}개",
                    "consentRefused" to false,
                    "sdk" to Build.VERSION.SDK_INT
                )
            )
            return
        }
        val uris = uriStrs.map { Uri.parse(it) }
        val log = StringBuilder("sdk=${Build.VERSION.SDK_INT} 복원 대상=${uris.size}개")
        runOnUiThread {
            val launch = {
                try {
                    val sender = MediaStore.createTrashRequest(
                        contentResolver, uris, false
                    ).intentSender
                    pendingDelete = result
                    pendingDeleteRefused = false
                    pendingTrashRestore = true
                    pendingDeleteUris = uris
                    pendingDeleteDone = mutableListOf()
                    pendingDeleteLog = log
                    startIntentSenderForResult(
                        sender, deleteRequestCode, null, 0, 0, 0
                    )
                } catch (e: Exception) {
                    log.append("\n복원 동의 창 실패: ${e.javaClass.simpleName} ${e.message}")
                    result.success(
                        mapOf(
                            "restored" to emptyList<String>(),
                            "log" to log.toString(),
                            "consentRefused" to false,
                            "sdk" to Build.VERSION.SDK_INT
                        )
                    )
                }
            }
            if (activityResumed) {
                launch()
            } else {
                log.append("\n앱이 뒤에 있어 복원 동의를 복귀 때 띄움")
                pendingConsentLaunch = launch
            }
        }
    }

    /** 휴지통에 있는지 (API 30+ QUERY_ARG_MATCH_TRASHED). */
    private fun isTrashed(uri: Uri): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        return try {
            val args = android.os.Bundle().apply {
                putInt(
                    MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_ONLY
                )
            }
            contentResolver.query(
                uri, arrayOf(MediaStore.MediaColumns._ID), args, null
            )?.use { it.moveToFirst() } ?: false
        } catch (_: Exception) {
            false
        }
    }

    /**
     * 파일 확인 정보 (되돌리기 전 검증). 휴지통 항목까지 포함해 찾는다.
     * SAF 문서 URI는 DocumentsContract 열로 읽는다.
     */
    private fun mediaInfo(uri: Uri): Map<String, Any?> {
        if (DocumentsContract.isDocumentUri(this, uri)) {
            return try {
                contentResolver.query(
                    uri,
                    arrayOf(
                        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                        DocumentsContract.Document.COLUMN_SIZE,
                        DocumentsContract.Document.COLUMN_LAST_MODIFIED
                    ),
                    null, null, null
                )?.use { c ->
                    if (!c.moveToFirst()) {
                        mapOf("exists" to false)
                    } else {
                        mapOf(
                            "exists" to true,
                            "name" to (c.getString(0) ?: ""),
                            "size" to if (c.isNull(1)) 0L else c.getLong(1),
                            "modified" to if (c.isNull(2)) 0L else c.getLong(2),
                            "relativePath" to "",
                            "isTrashed" to false
                        )
                    }
                } ?: mapOf("exists" to false, "error" to true)
            } catch (_: Exception) {
                // 권한 부족·조회 오류를 "파일 없음"으로 단정하지 않는다.
                mapOf("exists" to false, "error" to true)
            }
        }
        val cols = mutableListOf(
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_MODIFIED
        )
        if (Build.VERSION.SDK_INT >= 29) {
            cols.add(MediaStore.MediaColumns.RELATIVE_PATH)
        }
        if (Build.VERSION.SDK_INT >= 30) {
            cols.add(MediaStore.MediaColumns.IS_TRASHED)
        }
        fun read(cursor: android.database.Cursor): Map<String, Any?> {
            val nameIdx = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
            val sizeIdx = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
            val modIdx = cursor.getColumnIndex(MediaStore.MediaColumns.DATE_MODIFIED)
            val relIdx = cursor.getColumnIndex(MediaStore.MediaColumns.RELATIVE_PATH)
            val trashIdx = cursor.getColumnIndex(MediaStore.MediaColumns.IS_TRASHED)
            return mapOf(
                "exists" to true,
                "name" to if (nameIdx >= 0) (cursor.getString(nameIdx) ?: "") else "",
                "size" to if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                    cursor.getLong(sizeIdx)
                } else 0L,
                "modified" to if (modIdx >= 0 && !cursor.isNull(modIdx)) {
                    cursor.getLong(modIdx) * 1000L
                } else 0L,
                "relativePath" to if (relIdx >= 0) {
                    cursor.getString(relIdx) ?: ""
                } else "",
                "isTrashed" to (trashIdx >= 0 && !cursor.isNull(trashIdx) &&
                    cursor.getInt(trashIdx) != 0)
            )
        }
        return try {
            if (Build.VERSION.SDK_INT >= 30) {
                val args = android.os.Bundle().apply {
                    putInt(
                        MediaStore.QUERY_ARG_MATCH_TRASHED,
                        MediaStore.MATCH_INCLUDE
                    )
                }
                contentResolver.query(uri, cols.toTypedArray(), args, null)
                    ?.use { c -> if (c.moveToFirst()) read(c) else mapOf("exists" to false) }
                    ?: mapOf("exists" to false)
            } else {
                contentResolver.query(uri, cols.toTypedArray(), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) read(c) else mapOf("exists" to false) }
                    ?: mapOf("exists" to false, "error" to true)
            }
        } catch (_: Exception) {
            mapOf("exists" to false, "error" to true)
        }
    }

    /**
     * 앱 소유 복사본을 동의 없이 휴지통으로 보낸다 (되돌리기).
     * 소유 파일의 IS_TRASHED 직접 변경이 안 되면 false를 돌려주고
     * Dart가 삭제 동의 경로로 폴백한다.
     */
    private fun trashOwn(uri: Uri): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        if (DocumentsContract.isDocumentUri(this, uri)) return false
        return try {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_TRASHED, 1)
            }
            contentResolver.update(uri, values, null, null) > 0 && isTrashed(uri)
        } catch (_: Exception) {
            false
        }
    }

    /**
     * 복구 후 갤러리 폴더 정리. 폴더에 표지(_표지) 말고 다른 미디어가
     * 하나라도 남아 있으면 아무것도 지우지 않는다. 표지만 남았으면
     * 표지를 지워 빈 폴더가 갤러리에서 사라지게 한다.
     * 반환: coversDeleted(지운 표지 수), remaining(남은 미디어 수,
     * -1이면 조회 실패라 건드리지 않음).
     */
    private fun cleanupOrganizedFolder(relativePath: String): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29) {
            val base = Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_PICTURES
            )
            val sub = relativePath.removePrefix("Pictures/").removePrefix("Pictures")
            val dir = File(base, sub)
            val files = dir.listFiles()?.filter { it.isFile } ?: emptyList()
            val others = files.filter { !it.name.startsWith("_표지") }
            if (others.isNotEmpty()) {
                return mapOf("coversDeleted" to 0, "remaining" to others.size)
            }
            val deleted = deleteCoverInMediaStore(relativePath)
            val left = dir.listFiles()?.count { it.isFile } ?: 0
            if (left == 0) try { dir.delete() } catch (_: Exception) {}
            return mapOf("coversDeleted" to deleted, "remaining" to left)
        }
        var remaining = 0
        try {
            for (collection in listOf(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            )) {
                val args = android.os.Bundle().apply {
                    putString(
                        android.content.ContentResolver.QUERY_ARG_SQL_SELECTION,
                        "(${MediaStore.MediaColumns.RELATIVE_PATH} = ? OR " +
                            "${MediaStore.MediaColumns.RELATIVE_PATH} = ?) AND " +
                            "${MediaStore.MediaColumns.DISPLAY_NAME} NOT LIKE ? ESCAPE '\\'"
                    )
                    putStringArray(
                        android.content.ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                        arrayOf(relativePath, "$relativePath/", "\\_표지%")
                    )
                    if (Build.VERSION.SDK_INT >= 30) {
                        putInt(
                            MediaStore.QUERY_ARG_MATCH_TRASHED,
                            MediaStore.MATCH_EXCLUDE
                        )
                    }
                }
                contentResolver.query(
                    collection,
                    arrayOf(MediaStore.MediaColumns._ID),
                    args,
                    null
                )?.use { c -> remaining += c.count }
                    ?: return mapOf("coversDeleted" to 0, "remaining" to -1)
            }
        } catch (e: Exception) {
            nativeLog("폴더 정리 조회 실패 $relativePath: ${e.javaClass.simpleName} ${e.message}")
            return mapOf("coversDeleted" to 0, "remaining" to -1)
        }
        if (remaining > 0) {
            return mapOf("coversDeleted" to 0, "remaining" to remaining)
        }
        val deleted = deleteCoverInMediaStore(relativePath)
        return mapOf("coversDeleted" to deleted, "remaining" to 0)
    }

    /**
     * 복구 후 SAF 폴더 정리. segments 폴더 안에 표지만 남았으면
     * 표지를 지우고, 비면 폴더까지 지운다. 다른 파일이 있으면
     * 아무것도 지우지 않는다.
     */
    private fun cleanupSafFolder(
        treeUri: Uri,
        segments: List<String>
    ): Map<String, Any?> {
        return try {
            var docId = DocumentsContract.getTreeDocumentId(treeUri)
            for (seg in segments) {
                val child = children(treeUri, docId).firstOrNull {
                    it.name == seg &&
                        it.mime == DocumentsContract.Document.MIME_TYPE_DIR
                } ?: return mapOf("coversDeleted" to 0, "remaining" to 0)
                docId = child.docId
            }
            val kids = children(treeUri, docId)
            val others = kids.filter { !it.name.startsWith("_표지") }
            if (others.isNotEmpty()) {
                return mapOf("coversDeleted" to 0, "remaining" to others.size)
            }
            var deleted = 0
            for (kid in kids) {
                try {
                    if (DocumentsContract.deleteDocument(
                            contentResolver, docUri(treeUri, kid.docId)
                        )
                    ) deleted++
                } catch (_: Exception) {}
            }
            val left = children(treeUri, docId).size
            if (left == 0 && segments.isNotEmpty()) {
                try {
                    DocumentsContract.deleteDocument(
                        contentResolver, docUri(treeUri, docId)
                    )
                } catch (_: Exception) {}
            }
            mapOf("coversDeleted" to deleted, "remaining" to left)
        } catch (e: Exception) {
            nativeLog("SAF 폴더 정리 실패: ${e.javaClass.simpleName} ${e.message}")
            mapOf("coversDeleted" to 0, "remaining" to -1)
        }
    }

    /**
     * SAF 지정 폴더 아래 segments 폴더가 비어 있을 때만 지운다.
     * 자식이 하나라도 있으면(사용자 파일·표지 등) 건드리지 않는다.
     */
    private fun deleteDirIfEmpty(treeUri: Uri, segments: List<String>): Boolean {
        return try {
            var docId = DocumentsContract.getTreeDocumentId(treeUri)
            for (seg in segments) {
                val child = children(treeUri, docId).firstOrNull {
                    it.name == seg &&
                        it.mime == DocumentsContract.Document.MIME_TYPE_DIR
                } ?: return false
                docId = child.docId
            }
            if (children(treeUri, docId).isNotEmpty()) return false
            DocumentsContract.deleteDocument(
                contentResolver, docUri(treeUri, docId)
            )
        } catch (_: Exception) {
            false
        }
    }

    /**
     * 파일 경로(사진 선택기 사본 등)에서 EXIF GPS·촬영일 읽기 (K-5).
     * 사본 자체에서 위치가 지워졌으면 여기서도 안 읽힌다.
     */
    private fun readExifFile(path: String): Map<String, Any?> {
        var lat: Double? = null
        var lng: Double? = null
        var date: String? = null
        var offset: String? = null
        try {
            val exif = ExifInterface(path)
            val out = FloatArray(2)
            if (exif.getLatLong(out) && !(out[0] == 0f && out[1] == 0f)) {
                lat = out[0].toDouble()
                lng = out[1].toDouble()
            }
            date = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
                ?: exif.getAttribute(ExifInterface.TAG_DATETIME)
            if (Build.VERSION.SDK_INT >= 24) {
                offset = exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL)
            }
        } catch (_: Exception) {
        }
        return mapOf("lat" to lat, "lng" to lng, "date" to date, "offset" to offset)
    }

    /**
     * 네이티브 ExifInterface로 GPS·촬영일을 읽습니다 (JPEG/HEIC/PNG/WebP).
     * 1) SAF 문서 URI를 MediaStore URI로 바꿔 setRequireOriginal로 원본(위치 포함) 시도
     * 2) MediaStore URI 그대로 3) SAF URI 그대로 순서로 시도합니다.
     */
    private fun readExif(uri: Uri): Map<String, Any?> {
        var lat: Double? = null
        var lng: Double? = null
        var date: String? = null
        var offset: String? = null

        fun tryParse(u: Uri) {
            try {
                contentResolver.openInputStream(u)?.use { input ->
                    val exif = ExifInterface(input)
                    if (lat == null) {
                        val out = FloatArray(2)
                        if (exif.getLatLong(out) && !(out[0] == 0f && out[1] == 0f)) {
                            lat = out[0].toDouble()
                            lng = out[1].toDouble()
                        }
                    }
                    if (date == null) {
                        date = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
                            ?: exif.getAttribute(ExifInterface.TAG_DATETIME)
                    }
                    if (offset == null && Build.VERSION.SDK_INT >= 24) {
                        // 촬영시각 UTC 변환용 OffsetTimeOriginal (#27)
                        offset = exif.getAttribute(
                            ExifInterface.TAG_OFFSET_TIME_ORIGINAL
                        )
                    }
                }
            } catch (_: Exception) {
            }
        }

        if (Build.VERSION.SDK_INT >= 29) {
            val mediaUri = try {
                MediaStore.getMediaUri(this, uri)
            } catch (_: Exception) {
                null
            }
            if (mediaUri != null) {
                if (hasMediaLocation()) {
                    try {
                        tryParse(MediaStore.setRequireOriginal(mediaUri))
                    } catch (_: Exception) {
                    }
                }
                if (lat == null) tryParse(mediaUri)
            }
        }
        if (lat == null || date == null || offset == null) tryParse(uri)
        return mapOf("lat" to lat, "lng" to lng, "date" to date, "offset" to offset)
    }

    /**
     * 영상 메타데이터: MediaMetadataRetriever로 촬영 위치(ISO6709)·촬영일·재생 시간.
     * 위치는 ACCESS_MEDIA_LOCATION이 있어야 원본(setRequireOriginal)에서 읽힌다.
     * date는 Dart의 EXIF 날짜 파서가 읽는 "yyyy:MM:dd HH:mm:ss" 형식으로 반환.
     */
    private fun readVideoMeta(uri: Uri?, path: String?): Map<String, Any?> {
        var lat: Double? = null
        var lng: Double? = null
        var date: String? = null
        var durationMs: Long? = null

        fun parseLocation(loc: String?) {
            if (loc.isNullOrBlank() || lat != null) return
            // 예: +37.5665+126.9780/ 또는 +37.5665+126.9780+12.3/
            val m = Regex("""^([+-]\d+(?:\.\d+)?)([+-]\d+(?:\.\d+)?)""")
                .find(loc.trim()) ?: return
            val la = m.groupValues[1].toDoubleOrNull() ?: return
            val ln = m.groupValues[2].toDoubleOrNull() ?: return
            if (la == 0.0 && ln == 0.0) return
            lat = la
            lng = ln
        }

        fun parseDate(raw: String?) {
            if (raw.isNullOrBlank() || date != null) return
            // 예: 20261127T101530.000Z (UTC) 또는 20261127T101530
            val m = Regex("""^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})""")
                .find(raw.trim()) ?: return
            val g = m.groupValues
            date = "${g[1]}:${g[2]}:${g[3]} ${g[4]}:${g[5]}:${g[6]}"
        }

        fun tryRetriever(setSource: (MediaMetadataRetriever) -> Unit) {
            val r = MediaMetadataRetriever()
            try {
                setSource(r)
                parseLocation(
                    r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_LOCATION)
                )
                parseDate(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DATE))
                if (durationMs == null) {
                    durationMs = r.extractMetadata(
                        MediaMetadataRetriever.METADATA_KEY_DURATION
                    )?.toLongOrNull()
                }
            } catch (_: Exception) {
            } finally {
                try {
                    r.release()
                } catch (_: Exception) {
                }
            }
        }

        if (!path.isNullOrEmpty()) {
            tryRetriever { it.setDataSource(path) }
        } else if (uri != null) {
            if (Build.VERSION.SDK_INT >= 29 && hasMediaLocation()) {
                val mediaUri = try {
                    MediaStore.getMediaUri(this, uri) ?: uri
                } catch (_: Exception) {
                    uri
                }
                try {
                    tryRetriever {
                        it.setDataSource(this, MediaStore.setRequireOriginal(mediaUri))
                    }
                } catch (_: Exception) {
                }
            }
            if (lat == null || date == null) {
                tryRetriever { it.setDataSource(this, uri) }
            }
        }
        return mapOf(
            "lat" to lat, "lng" to lng, "date" to date, "duration" to durationMs
        )
    }

    /** 영상/사진을 외부 플레이어·뷰어로 열기 (전체화면 재생 버튼용). */
    private fun openMedia(uriStr: String?, path: String?, name: String): Boolean {
        return try {
            val uri = when {
                !uriStr.isNullOrEmpty() -> Uri.parse(uriStr)
                !path.isNullOrEmpty() ->
                    androidx.core.content.FileProvider.getUriForFile(
                        this, "$packageName.fileprovider", File(path)
                    )
                else -> return false
            }
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeOf(name))
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK
                )
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun sha256Hex(digest: MessageDigest): String =
        digest.digest().joinToString("") { "%02x".format(it) }

    private fun isNoSpace(e: Throwable): Boolean {
        var cur: Throwable? = e
        while (cur != null) {
            val m = cur.message ?: ""
            if (m.contains("No space", ignoreCase = true) ||
                m.contains("ENOSPC", ignoreCase = true)
            ) return true
            cur = cur.cause
        }
        return false
    }

    /**
     * content URI 원본을 파일로 스트리밍 복사 (큰 영상도 메모리에 올리지 않음).
     * 복사하며 SHA-256을 계산해 반환한다. 실패하면 부분 파일을 지운다.
     * 호출 측은 임시 경로에 받아 해시를 대조한 뒤 최종 이름으로 확정한다.
     */
    private fun copyToFile(src: String, destPath: String): Map<String, Any?> {
        val dest = File(destPath)
        dest.parentFile?.mkdirs()
        val input = if (src.startsWith("content://")) {
            contentResolver.openInputStream(Uri.parse(src))
        } else {
            File(src).inputStream()
        } ?: throw IllegalStateException("원본을 열 수 없어요")
        val digest = MessageDigest.getInstance("SHA-256")
        var size = 0L
        try {
            input.use { ins ->
                FileOutputStream(dest).use { out ->
                    val buf = ByteArray(1024 * 1024)
                    while (true) {
                        val n = ins.read(buf)
                        if (n < 0) break
                        digest.update(buf, 0, n)
                        out.write(buf, 0, n)
                        size += n
                    }
                    out.flush()
                }
            }
        } catch (e: Exception) {
            try { dest.delete() } catch (_: Exception) {}
            if (isNoSpace(e)) throw IllegalStateException("저장 공간이 부족해요")
            throw e
        }
        return mapOf("size" to size, "sha256" to sha256Hex(digest))
    }

    private fun savedFolderInfo(): Map<String, Any?>? =
        savedFolderInfo("treeUri", "treeName")

    private fun savedDestFolderInfo(): Map<String, Any?>? =
        savedFolderInfo("destTreeUri", "destTreeName")

    private fun savedFolderInfo(uriKey: String, nameKey: String): Map<String, Any?>? {
        val uriStr = prefs().getString(uriKey, null) ?: return null
        val uri = Uri.parse(uriStr)
        val granted = contentResolver.persistedUriPermissions.any {
            it.uri == uri && it.isReadPermission && it.isWritePermission
        }
        if (!granted) return null
        return mapOf(
            "treeUri" to uriStr,
            "name" to (prefs().getString(nameKey, null) ?: docName(treeDocUri(uri)) ?: "지정 폴더")
        )
    }

    private fun treeDocUri(treeUri: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(
            treeUri, DocumentsContract.getTreeDocumentId(treeUri)
        )

    private fun childrenUri(treeUri: Uri, docId: String): Uri =
        DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)

    private fun docUri(treeUri: Uri, docId: String): Uri =
        DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)

    private fun docName(uri: Uri): String? {
        contentResolver.query(
            uri, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null
        )?.use { c -> if (c.moveToFirst()) return c.getString(0) }
        return null
    }

    private data class Child(val docId: String, val name: String, val mime: String, val modified: Long, val size: Long = -1L)

    private fun children(treeUri: Uri, parentDocId: String): List<Child> {
        val out = mutableListOf<Child>()
        val cols = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
            DocumentsContract.Document.COLUMN_SIZE
        )
        contentResolver.query(childrenUri(treeUri, parentDocId), cols, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                out.add(
                    Child(
                        c.getString(0) ?: continue,
                        c.getString(1) ?: "",
                        c.getString(2) ?: "",
                        if (c.isNull(3)) 0L else c.getLong(3),
                        if (c.isNull(4)) -1L else c.getLong(4)
                    )
                )
            }
        }
        return out
    }

    /**
     * 지정 폴더(SAF) 안 사진+영상 나열. 현재 Dart UI 경로는 앨범/선택기를
     * 쓰므로 호출자가 없지만, 상한이 조용히 적용되지 않게 기간 조건과
     * 잘림 플래그를 함께 돌려준다 (K-1). 기간은 수정시각 기준.
     * 반환: {photos, truncated, limit}. total은 세지 않는다(-1).
     */
    private fun listPhotos(
        treeUri: Uri,
        fromMs: Long?,
        toMsExclusive: Long?,
        limit: Int
    ): Map<String, Any?> {
        val exts = listOf(
            ".jpg", ".jpeg", ".png", ".heic", ".heif", ".webp",
            ".mp4", ".mov", ".m4v", ".3gp", ".mkv", ".webm"
        )
        val videoExts = listOf(".mp4", ".mov", ".m4v", ".3gp", ".mkv", ".webm")
        val skipDirs = setOf("여행사진", "TravelPhotos", "旅行写真")
        val out = mutableListOf<Map<String, Any?>>()
        var truncated = false
        fun walk(docId: String) {
            if (out.size >= limit) {
                truncated = true
                return
            }
            for (child in children(treeUri, docId)) {
                if (out.size >= limit) {
                    truncated = true
                    return
                }
                if (child.mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (child.name !in skipDirs) walk(child.docId)
                } else if (child.mime.startsWith("image/") ||
                    child.mime.startsWith("video/") ||
                    exts.any { child.name.lowercase().endsWith(it) }
                ) {
                    if (fromMs != null && toMsExclusive != null &&
                        (child.modified < fromMs || child.modified >= toMsExclusive)
                    ) {
                        continue
                    }
                    out.add(
                        mapOf(
                            "uri" to docUri(treeUri, child.docId).toString(),
                            "name" to child.name,
                            "modified" to child.modified,
                            "isVideo" to (child.mime.startsWith("video/") ||
                                videoExts.any {
                                    child.name.lowercase().endsWith(it)
                                })
                        )
                    )
                }
            }
        }
        walk(DocumentsContract.getTreeDocumentId(treeUri))
        // 수정시각 내림차순으로 맞춰 앨범 불러오기와 같은 순서로 본다.
        val sorted = out.sortedByDescending {
            (it["modified"] as? Number)?.toLong() ?: 0L
        }
        return mapOf(
            "photos" to sorted,
            "total" to -1,
            "truncated" to truncated,
            "limit" to limit
        )
    }

    /**
     * 개발자 모드 폴더 비교용: 하위 폴더까지 모든 파일 나열 (최대 10000개).
     * relPath는 지정 폴더 기준 상대 경로, size는 바이트.
     */
    private fun listAllFiles(treeUri: Uri): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        fun walk(docId: String, prefix: String) {
            if (out.size >= 10000) return
            val cols = arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                DocumentsContract.Document.COLUMN_SIZE
            )
            try {
                contentResolver.query(
                    childrenUri(treeUri, docId), cols, null, null, null
                )?.use { c ->
                    while (c.moveToNext()) {
                        if (out.size >= 10000) return
                        val childId = c.getString(0) ?: continue
                        val name = c.getString(1) ?: ""
                        val mime = c.getString(2) ?: ""
                        val modified = if (c.isNull(3)) 0L else c.getLong(3)
                        val size = if (c.isNull(4)) -1L else c.getLong(4)
                        if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                            walk(childId, if (prefix.isEmpty()) name else "$prefix/$name")
                        } else {
                            out.add(
                                mapOf(
                                    "uri" to docUri(treeUri, childId).toString(),
                                    "name" to name,
                                    "relPath" to
                                        if (prefix.isEmpty()) name else "$prefix/$name",
                                    "mime" to mime,
                                    "modified" to modified,
                                    "size" to size
                                )
                            )
                        }
                    }
                }
            } catch (_: Exception) {
            }
        }
        walk(DocumentsContract.getTreeDocumentId(treeUri), "")
        return out
    }

    private fun readHead(uri: Uri, maxBytes: Int): ByteArray {
        contentResolver.openInputStream(uri)?.use { input ->
            val buf = ByteArray(maxBytes)
            var total = 0
            while (total < maxBytes) {
                val n = input.read(buf, total, maxBytes - total)
                if (n < 0) break
                total += n
            }
            return buf.copyOf(total)
        }
        return ByteArray(0)
    }

    /**
     * 표시 크기에 맞는 해상도 단계 썸네일.
     * size는 긴 변 목표 px (작은 타일 480, 그리드 900, 큰 카드 1600,
     * 전체화면 2048). 단계별로 캐시 파일을 따로 둔다.
     * 영상은 대표 프레임(1초 지점)을 뽑아 같은 방식으로 캐시한다.
     */
    private fun thumbnail(uri: Uri?, path: String?, size: Int): String? {
        val target = size.coerceIn(160, 2560)
        // v3: 이전 캐시(작은 시스템 썸네일이 큰 단계로 저장됐을 수 있음) 무효화.
        // 키는 32비트 hashCode 충돌로 다른 사진 썸네일을 재사용하지 않게 SHA-256.
        val dir = File(cacheDir, "thumbs_v3").apply { mkdirs() }
        val key = (uri?.toString() ?: path ?: return null)
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(key.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
            .take(32)
        val file = File(dir, digest + "_" + target + ".jpg")
        if (file.exists() && file.length() > 0) return file.absolutePath
        var bmp: Bitmap? = null
        val isVideo = isVideoSource(uri, path)
        // 큰 단계(그리드 이상)는 시스템 썸네일을 쓰지 않는다. loadThumbnail은
        // 요청 크기를 채워도 내부적으로 작은 썸네일을 늘린 저화질일 수 있어
        // 큰 카드에서 흐리게 보인다. 원본을 직접 디코딩한다.
        if (uri != null && Build.VERSION.SDK_INT >= 29 && (isVideo || target <= 640)) {
            try {
                val thumb = contentResolver.loadThumbnail(uri, Size(target, target), null)
                // SAF 문서 URI는 요청 크기와 무관하게 작은 내장 썸네일(160~320px)이
                // 돌아오는 경우가 많다. 목표보다 한참 작으면 버리고 원본을 디코딩한다.
                // 영상 프레임은 loadThumbnail이 적당한 크기를 주면 그대로 쓴다.
                if (maxOf(thumb.width, thumb.height) >= target * 3 / 4 ||
                    (isVideo && maxOf(thumb.width, thumb.height) >= 320)
                ) {
                    bmp = thumb
                }
            } catch (_: Exception) {
            }
        }
        if (bmp == null && isVideo) {
            bmp = videoFrame(uri, path, target)
        }
        if (bmp == null && uri != null && !isVideo) {
            try {
                // 원본 크기를 먼저 읽고 목표 해상도에 맞는 샘플링으로 디코딩
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                contentResolver.openInputStream(uri)?.use {
                    BitmapFactory.decodeStream(it, null, bounds)
                }
                var sample = 1
                while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= target) {
                    sample *= 2
                }
                val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                bmp = contentResolver.openInputStream(uri)?.use {
                    BitmapFactory.decodeStream(it, null, opts)
                }
                // EXIF 방향 보정 (loadThumbnail 경로는 시스템이 처리)
                val src = bmp
                if (src != null) {
                    val orientation = try {
                        contentResolver.openInputStream(uri)?.use {
                            ExifInterface(it).getAttributeInt(
                                ExifInterface.TAG_ORIENTATION,
                                ExifInterface.ORIENTATION_NORMAL
                            )
                        } ?: ExifInterface.ORIENTATION_NORMAL
                    } catch (_: Exception) {
                        ExifInterface.ORIENTATION_NORMAL
                    }
                    val degrees = when (orientation) {
                        ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                        ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                        ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                        else -> 0f
                    }
                    if (degrees != 0f) {
                        val matrix = Matrix().apply { postRotate(degrees) }
                        bmp = Bitmap.createBitmap(src, 0, 0, src.width, src.height, matrix, true)
                    }
                }
            } catch (_: Exception) {
            }
        }
        if (bmp == null && path != null && !isVideo) {
            try {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, bounds)
                var sample = 1
                while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= target) {
                    sample *= 2
                }
                bmp = BitmapFactory.decodeFile(
                    path, BitmapFactory.Options().apply { inSampleSize = sample }
                )
            } catch (_: Exception) {
            }
        }
        if (bmp == null && uri != null && Build.VERSION.SDK_INT >= 29) {
            // 원본 디코딩 실패(HEIC 등) 시 마지막 수단으로 시스템 썸네일 사용.
            // null을 반환하면 작은 기본 썸네일이 큰 카드에 늘어나 보인다.
            try {
                bmp = contentResolver.loadThumbnail(uri, Size(target, target), null)
            } catch (_: Exception) {
            }
        }
        val b = bmp ?: return null
        val quality = if (target > 640) 92 else 88
        FileOutputStream(file).use { b.compress(Bitmap.CompressFormat.JPEG, quality, it) }
        return file.absolutePath
    }

    private fun isVideoSource(uri: Uri?, path: String?): Boolean {
        val videoExts = listOf(".mp4", ".mov", ".m4v", ".3gp", ".mkv", ".webm", ".avi")
        if (path != null && videoExts.any { path.lowercase().endsWith(it) }) return true
        if (uri != null) {
            val type = try {
                contentResolver.getType(uri)
            } catch (_: Exception) {
                null
            }
            if (type?.startsWith("video/") == true) return true
            if (uri.toString().contains("/video/")) return true
        }
        return false
    }

    /** 영상 대표 프레임 추출 + 회전 보정 + 목표 해상도로 축소. */
    private fun videoFrame(uri: Uri?, path: String?, target: Int): Bitmap? {
        val r = MediaMetadataRetriever()
        return try {
            if (!path.isNullOrEmpty()) {
                r.setDataSource(path)
            } else if (uri != null) {
                r.setDataSource(this, uri)
            } else {
                return null
            }
            val durationMs = r.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION
            )?.toLongOrNull() ?: 0L
            val atUs = if (durationMs > 2000) 1_000_000L else 0L
            var frame = r.getFrameAtTime(
                atUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC
            ) ?: r.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return null
            val rotation = r.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION
            )?.toIntOrNull() ?: 0
            if (rotation != 0) {
                val matrix = Matrix().apply { postRotate(rotation.toFloat()) }
                frame = Bitmap.createBitmap(
                    frame, 0, 0, frame.width, frame.height, matrix, true
                )
            }
            val longest = maxOf(frame.width, frame.height)
            if (longest > target) {
                val scale = target.toFloat() / longest
                frame = Bitmap.createScaledBitmap(
                    frame,
                    (frame.width * scale).toInt().coerceAtLeast(1),
                    (frame.height * scale).toInt().coerceAtLeast(1),
                    true
                )
            }
            frame
        } catch (_: Exception) {
            null
        } finally {
            try {
                r.release()
            } catch (_: Exception) {
            }
        }
    }

    /** segments 경로의 폴더들을 만들거나 찾아서 최종 폴더 docUri 반환 */
    private fun ensureDir(treeUri: Uri, segments: List<String>): Uri {
        var parentId = DocumentsContract.getTreeDocumentId(treeUri)
        for (seg in segments) {
            val existing = children(treeUri, parentId).firstOrNull {
                it.mime == DocumentsContract.Document.MIME_TYPE_DIR && it.name == seg
            }
            parentId = existing?.docId ?: run {
                val created = DocumentsContract.createDocument(
                    contentResolver, docUri(treeUri, parentId),
                    DocumentsContract.Document.MIME_TYPE_DIR, seg
                ) ?: throw IllegalStateException("폴더를 만들 수 없어요: $seg")
                DocumentsContract.getDocumentId(created)
            }
        }
        return docUri(treeUri, parentId)
    }

    private fun uniqueName(destDirUri: Uri, name: String): String {
        // destDirUri는 tree 기반 docUri — 자식 이름 조회로 충돌 회피
        val treeId = DocumentsContract.getTreeDocumentId(destDirUri)
        val parentId = DocumentsContract.getDocumentId(destDirUri)
        val names = children(
            DocumentsContract.buildTreeDocumentUri(destDirUri.authority, treeId), parentId
        ).map { it.name }.toSet()
        if (name !in names) return name
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var n = 1
        while ("$stem ($n)$ext" in names) n++
        return "$stem ($n)$ext"
    }

    private fun mimeOf(name: String): String = when (name.lowercase().substringAfterLast('.', "")) {
        "png" -> "image/png"
        "heic" -> "image/heic"
        "heif" -> "image/heif"
        "webp" -> "image/webp"
        "gif" -> "image/gif"
        "bmp" -> "image/bmp"
        "tif", "tiff" -> "image/tiff"
        "dng" -> "image/x-adobe-dng"
        "avif" -> "image/avif"
        "mp4", "m4v" -> "video/mp4"
        "mov" -> "video/quicktime"
        "3gp" -> "video/3gpp"
        "mkv" -> "video/x-matroska"
        "webm" -> "video/webm"
        "avi" -> "video/x-msvideo"
        else -> "image/jpeg"
    }


    private fun openSource(src: String): java.io.InputStream? =
        if (src.startsWith("content://")) {
            contentResolver.openInputStream(Uri.parse(src))
        } else {
            try { File(src).inputStream() } catch (_: Exception) { null }
        }

    /** 스트림 전체를 읽어 (크기, SHA-256) 반환. */
    private fun hashStream(input: java.io.InputStream): Pair<Long, String> {
        val digest = MessageDigest.getInstance("SHA-256")
        var size = 0L
        input.use { ins ->
            val buf = ByteArray(1024 * 1024)
            while (true) {
                val n = ins.read(buf)
                if (n < 0) break
                digest.update(buf, 0, n)
                size += n
            }
        }
        return size to sha256Hex(digest)
    }

    private fun hashSource(src: String): Pair<Long, String>? =
        openSource(src)?.let { hashStream(it) }

    private fun hashUri(uri: Uri): Pair<Long, String>? = try {
        contentResolver.openInputStream(uri)?.let { hashStream(it) }
    } catch (_: Exception) {
        null
    }

    private fun sourceMime(src: String, name: String): String {
        if (src.startsWith("content://")) {
            try {
                contentResolver.getType(Uri.parse(src))?.let { return it }
            } catch (_: Exception) {
            }
        }
        return mimeOf(name)
    }

    /**
     * 원본(src)과 목적지 기존 파일(destUri)이 같은 파일인지 판정.
     * PinPiece 폴더를 원본으로 같은 폴더에 다시 이동 정리하면 목적지의
     * 기존 파일이 원본 그 자체라, 이동 모드에서 지우면 유일한 정리본이
     * 사라진다. URI 문자열이 달라도(문서 URI 인코딩, 파일 경로 vs
     * MediaStore URI) 같은 파일이면 잡아낸다.
     */
    private fun isSameSourceFile(src: String, destUri: Uri): Boolean {
        if (src == destUri.toString()) return true
        try {
            val srcUri = if (src.startsWith("content://") || src.startsWith("file://")) {
                Uri.parse(src)
            } else null
            // SAF 문서 URI: authority + documentId 비교
            if (srcUri != null &&
                DocumentsContract.isDocumentUri(this, srcUri) &&
                DocumentsContract.isDocumentUri(this, destUri)
            ) {
                return srcUri.authority == destUri.authority &&
                    DocumentsContract.getDocumentId(srcUri) ==
                    DocumentsContract.getDocumentId(destUri)
            }
            fun pathOf(uri: Uri?, raw: String): String? = when {
                uri == null -> raw
                uri.scheme == "file" -> uri.path
                else -> null
            }
            val srcPath = pathOf(srcUri, src)
            val destPath = if (destUri.scheme == "file") destUri.path else null
            if (srcPath != null && destPath != null) {
                return File(srcPath).canonicalPath == File(destPath).canonicalPath
            }
            // Android 9 이하: 원본이 MediaStore URI, 목적지가 파일 경로인 경우
            // DATA 컬럼(실제 경로)으로 비교한다.
            if (srcUri != null && srcUri.scheme == "content" && destPath != null) {
                contentResolver.query(
                    srcUri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null
                )?.use { c ->
                    if (c.moveToFirst() && !c.isNull(0)) {
                        return File(c.getString(0)).canonicalPath ==
                            File(destPath).canonicalPath
                    }
                }
            }
        } catch (_: Exception) {
        }
        return false
    }

    /**
     * 갤러리 폴더의 기존 _표지 파일 삭제 (표지 교체용).
     * 지운 개수를 돌려준다. 우리가 만들지 않은 파일은 삭제가 거부될 수
     * 있어 개별로 잡아 계속 진행한다.
     */
    private fun deleteCoverInMediaStore(
        relativePath: String,
        excludeUri: String? = null
    ): Int {
        // 캐시에 지운 표지가 남지 않게 무효화
        folderCache.keys.removeAll { it.endsWith("|$relativePath") }
        if (Build.VERSION.SDK_INT < 29) {
            val base = Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_PICTURES
            )
            val sub = relativePath.removePrefix("Pictures/").removePrefix("Pictures")
            val dir = File(base, sub)
            var deleted = 0
            dir.listFiles()?.forEach { f ->
                if (f.isFile && f.name.startsWith("_표지") &&
                    Uri.fromFile(f).toString() != excludeUri
                ) {
                    try {
                        if (f.delete()) {
                            deleted++
                        } else {
                            nativeLog("기존 표지 삭제 거부: ${f.path}")
                        }
                    } catch (e: Exception) {
                        nativeLog(
                            "기존 표지 삭제 실패 ${f.path}: " +
                                "${e.javaClass.simpleName} ${e.message}"
                        )
                    }
                }
            }
            return deleted
        }
        var deleted = 0
        val uris = mutableListOf<Uri>()
        try {
            contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                arrayOf(MediaStore.MediaColumns._ID),
                "(${MediaStore.MediaColumns.RELATIVE_PATH} = ? OR " +
                    "${MediaStore.MediaColumns.RELATIVE_PATH} = ?) AND " +
                    "${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ? ESCAPE '\\'",
                arrayOf(relativePath, "$relativePath/", "\\_표지%"),
                null
            )?.use { c ->
                while (c.moveToNext()) {
                    uris.add(
                        ContentUris.withAppendedId(
                            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, c.getLong(0)
                        )
                    )
                }
            }
        } catch (e: Exception) {
            nativeLog(
                "기존 표지 조회 실패 $relativePath: " +
                    "${e.javaClass.simpleName} ${e.message}"
            )
        }
        for (uri in uris) {
            if (uri.toString() == excludeUri) continue
            try {
                if (contentResolver.delete(uri, null, null) > 0) {
                    deleted++
                } else {
                    nativeLog("기존 표지 삭제 거부: $uri")
                }
            } catch (e: Exception) {
                nativeLog(
                    "기존 표지 삭제 실패 $uri: " +
                        "${e.javaClass.simpleName} ${e.message}"
                )
            }
        }
        return deleted
    }

    /** 지정 폴더(SAF)의 기존 _표지 파일 삭제 (표지 교체용). */
    private fun deleteCoverInDir(
        destDirUri: Uri,
        excludeName: String? = null
    ): Int {
        val treeId = DocumentsContract.getTreeDocumentId(destDirUri)
        val parentId = DocumentsContract.getDocumentId(destDirUri)
        val treeUri = DocumentsContract.buildTreeDocumentUri(
            destDirUri.authority, treeId
        )
        var deleted = 0
        for (child in children(treeUri, parentId)) {
            if (!child.name.startsWith("_표지")) continue
            if (child.name == excludeName) continue
            try {
                if (DocumentsContract.deleteDocument(
                        contentResolver, docUri(treeUri, child.docId)
                    )
                ) {
                    deleted++
                } else {
                    nativeLog("기존 표지 삭제 거부(SAF): ${child.name}")
                }
            } catch (e: Exception) {
                nativeLog(
                    "기존 표지 삭제 실패(SAF) ${child.name}: " +
                        "${e.javaClass.simpleName} ${e.message}"
                )
            }
        }
        return deleted
    }

    /**
     * 표지 교체 (갤러리 폴더): 새 표지를 임시 이름으로 먼저 쓰고
     * 해시 검증이 끝난 뒤에야 기존 표지를 지우고 최종 이름으로
     * 바꾼다. 복사가 실패하면 기존 표지가 그대로 남는다.
     * 기존 표지 삭제가 거부되면 로그를 남기고, 이름 변경이
     * 자동 리네이밍됐는지도 확인해 돌려준다.
     */
    private fun replaceCoverInMediaStore(
        src: String,
        relativePath: String,
        name: String,
        takenMs: Long
    ): Map<String, Any?> {
        val dot = name.lastIndexOf('.')
        val ext = if (dot > 0) name.substring(dot) else ".jpg"
        val tempName = "pinpiece-cover-tmp-${System.currentTimeMillis()}$ext"
        // 1) 임시 이름으로 검증 복사 (실패 시 예외, 기존 표지 유지)
        val copied = copyToMediaStore(src, relativePath, tempName, false, takenMs)
        val tempUri = copied["uri"] as? String
            ?: throw IllegalStateException("표지 임시 복사 결과를 받지 못했어요")
        // 2) 기존 표지 삭제 (임시 표지는 제외, 거부 시 로그)
        val deleted = deleteCoverInMediaStore(relativePath, excludeUri = tempUri)
        // 3) 최종 이름으로 변경
        var finalName = tempName
        try {
            if (tempUri.startsWith("file://")) {
                // Android 9 이하: 파일 이름 직접 변경 + 미디어 스캔
                val tempFile = File(Uri.parse(tempUri).path ?: "")
                val destFile = File(tempFile.parentFile, name)
                if (tempFile.renameTo(destFile)) {
                    finalName = name
                    MediaScannerConnection.scanFile(
                        this, arrayOf(destFile.absolutePath),
                        arrayOf(mimeOf(name)), null
                    )
                } else {
                    nativeLog("표지 이름 변경 거부: $tempName → $name")
                }
            } else {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            }
            val updated = contentResolver.update(Uri.parse(tempUri), values, null, null)
            if (updated <= 0) {
                nativeLog("표지 이름 변경 거부: $tempName → $name")
            } else {
                contentResolver.query(
                    Uri.parse(tempUri),
                    arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
                    null, null, null
                )?.use { c ->
                    if (c.moveToFirst() && !c.isNull(0)) {
                        finalName = c.getString(0) ?: tempName
                    }
                }
                if (finalName != name) {
                    nativeLog("표지 이름이 자동 변경됨: $name → $finalName")
                }
            }
            }
        } catch (e: Exception) {
            nativeLog(
                "표지 이름 변경 실패 $tempName → $name: " +
                    "${e.javaClass.simpleName} ${e.message}"
            )
        }
        folderCache.keys.removeAll { it.endsWith("|$relativePath") }
        return mapOf(
            "uri" to tempUri,
            "name" to finalName,
            "sha256" to copied["sha256"],
            "deletedOld" to deleted,
            "renamed" to (finalName == name)
        )
    }

    /** 표지 교체 (지정 폴더 SAF): 임시 이름 → 검증 → 기존 삭제 → 이름 변경. */
    private fun replaceCoverInDir(
        src: String,
        destDirUri: Uri,
        name: String
    ): Map<String, Any?> {
        val dot = name.lastIndexOf('.')
        val ext = if (dot > 0) name.substring(dot) else ".jpg"
        val tempName = "pinpiece-cover-tmp-${System.currentTimeMillis()}$ext"
        val copied = copyTo(src, destDirUri, tempName)
        val tempUri = copied["uri"] as? String
            ?: throw IllegalStateException("표지 임시 복사 결과를 받지 못했어요")
        val copiedName = copied["name"] as? String ?: tempName
        val deleted = deleteCoverInDir(destDirUri, excludeName = copiedName)
        var finalName = copiedName
        try {
            val renamed = DocumentsContract.renameDocument(
                contentResolver, Uri.parse(tempUri), name
            )
            if (renamed == null) {
                nativeLog("표지 이름 변경 거부(SAF): $copiedName → $name")
            } else {
                finalName = docName(renamed) ?: name
                if (finalName != name) {
                    nativeLog("표지 이름이 자동 변경됨(SAF): $name → $finalName")
                }
            }
        } catch (e: Exception) {
            nativeLog(
                "표지 이름 변경 실패(SAF) $copiedName → $name: " +
                    "${e.javaClass.simpleName} ${e.message}"
            )
        }
        return mapOf(
            "uri" to tempUri,
            "name" to finalName,
            "sha256" to copied["sha256"],
            "deletedOld" to deleted,
            "renamed" to (finalName == name)
        )
    }

    /**
     * 기본 저장 위치(Pictures/PinPiece/...)로 MediaStore 검증 복사.
     * 갤러리에 보이고 앱을 지워도 남는 위치다.
     * 같은 폴더에 같은 이름+같은 내용(해시)이 이미 있으면 복사하지 않고
     * alreadyExists=true로 돌려준다 (다시 정리해도 복사본이 늘지 않음).
     * IS_PENDING으로 쓰는 동안 갤러리에 부분 파일이 보이지 않게 하고,
     * 해시 검증이 끝난 뒤에만 공개한다. 실패하면 항목을 지운다.
     */
    private fun copyToMediaStore(
        src: String,
        relativePath: String,
        name: String,
        isVideo: Boolean,
        takenMs: Long
    ): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29) {
            return copyToPublicPicturesLegacy(src, relativePath, name)
        }
        val collection = if (isVideo) {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        } else {
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        }
        // 목적지 폴더의 기존 파일 (이름 → (uri, 크기)). 배치 중에는 캐시 재사용.
        val cacheKey = "$collection|$relativePath"
        val cached = folderCache[cacheKey]
        val existing: MutableMap<String, Pair<Uri, Long>>
        if (cached != null &&
            System.currentTimeMillis() - cached.first < folderCacheTtlMs
        ) {
            existing = cached.second
        } else {
            existing = mutableMapOf()
            try {
                contentResolver.query(
                    collection,
                    arrayOf(
                        MediaStore.MediaColumns._ID,
                        MediaStore.MediaColumns.DISPLAY_NAME,
                        MediaStore.MediaColumns.SIZE
                    ),
                    // MediaStore는 RELATIVE_PATH 끝에 '/'를 붙여 저장할 수 있다
                    "(${MediaStore.MediaColumns.RELATIVE_PATH} = ? OR " +
                        "${MediaStore.MediaColumns.RELATIVE_PATH} = ?)",
                    arrayOf(relativePath, "$relativePath/"),
                    null
                )?.use { c ->
                    while (c.moveToNext()) {
                        val n = c.getString(1) ?: continue
                        existing[n] =
                            ContentUris.withAppendedId(collection, c.getLong(0)) to
                            (if (c.isNull(2)) -1L else c.getLong(2))
                    }
                }
            } catch (_: Exception) {
                // 일부 접근·재설치 직후에는 기존 파일이 안 보일 수 있다.
                // 그 경우 중복 판정을 못 해 복사본이 생길 수 있어, Dart 쪽
                // 부분 접근 안내로 전체 허용을 유도한다.
            }
            folderCache[cacheKey] = System.currentTimeMillis() to existing
        }
        // 같은 이름 파일이 있으면 내용까지 대조해 중복인지 확정
        existing[name]?.let { (uri, _) ->
            val srcHash = hashSource(src)
            val destHash = hashUri(uri)
            if (srcHash != null && destHash != null &&
                srcHash.first == destHash.first && srcHash.second == destHash.second
            ) {
                return mapOf(
                    "uri" to uri.toString(),
                    "name" to name,
                    "size" to srcHash.first,
                    "sha256" to srcHash.second,
                    "alreadyExists" to true,
                    // 목적지 기존 파일이 원본 그 자체면 삭제 금지 신호
                    "sameFile" to isSameSourceFile(src, uri)
                )
            }
        }
        var finalName = name
        if (finalName in existing) {
            val dot = name.lastIndexOf('.')
            val stem = if (dot > 0) name.substring(0, dot) else name
            val ext = if (dot > 0) name.substring(dot) else ""
            var n = 1
            while ("$stem ($n)$ext" in existing) n++
            finalName = "$stem ($n)$ext"
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, finalName)
            put(MediaStore.MediaColumns.MIME_TYPE, sourceMime(src, finalName))
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            if (takenMs > 0) put(MediaStore.MediaColumns.DATE_TAKEN, takenMs)
        }
        val dest = contentResolver.insert(collection, values)
            ?: throw IllegalStateException("갤러리 폴더에 파일을 만들 수 없어요: $finalName")
        try {
            val input = openSource(src)
                ?: throw IllegalStateException("원본을 열 수 없어요: $name")
            val digest = MessageDigest.getInstance("SHA-256")
            var size = 0L
            input.use { ins ->
                val out = contentResolver.openOutputStream(dest)
                    ?: throw IllegalStateException("대상 파일에 쓸 수 없어요: $finalName")
                out.use {
                    val buf = ByteArray(1024 * 1024)
                    while (true) {
                        val n = ins.read(buf)
                        if (n < 0) break
                        digest.update(buf, 0, n)
                        it.write(buf, 0, n)
                        size += n
                    }
                    it.flush()
                }
            }
            val sourceHash = sha256Hex(digest)
            val verify = hashUri(dest)
                ?: throw IllegalStateException("복사본을 다시 읽을 수 없어요: $finalName")
            if (verify.second != sourceHash || verify.first != size) {
                throw IllegalStateException("복사본 검증 실패 (해시 불일치): $finalName")
            }
            val publish = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
                // 공개 시점에 MediaProvider가 파일 메타데이터로 DATE_TAKEN을
                // 다시 계산해, EXIF가 없는 사진(메신저 사본 등)은 삽입 때
                // 넣은 촬영일이 0으로 덮일 수 있다. 공개와 함께 다시 넣어
                // 정리본이 갤러리에서 촬영일 순으로 보이게 한다.
                if (takenMs > 0) put(MediaStore.MediaColumns.DATE_TAKEN, takenMs)
            }
            contentResolver.update(dest, publish, null, null)
            // 방금 넣은 파일을 캐시에 반영해 같은 배치의 다음 파일이
            // 중복 판정·이름 충돌을 바로 알 수 있게 한다.
            existing[finalName] = dest to size
            // 되돌리기 기록용 수정일 (지우기 전 같은 파일인지 확인).
            var modifiedMs = 0L
            try {
                contentResolver.query(
                    dest,
                    arrayOf(MediaStore.MediaColumns.DATE_MODIFIED),
                    null, null, null
                )?.use { c ->
                    if (c.moveToFirst() && !c.isNull(0)) {
                        modifiedMs = c.getLong(0) * 1000L
                    }
                }
            } catch (_: Exception) {
            }
            return mapOf(
                "uri" to dest.toString(),
                "name" to finalName,
                "size" to size,
                "sha256" to sourceHash,
                "alreadyExists" to false,
                "sameFile" to false,
                "modifiedMs" to modifiedMs
            )
        } catch (e: Exception) {
            try { contentResolver.delete(dest, null, null) } catch (_: Exception) {}
            if (isNoSpace(e)) throw IllegalStateException("저장 공간이 부족해요")
            throw e
        }
    }

    /** Android 9 이하: 공용 Pictures 폴더에 파일로 쓰고 미디어 스캔으로 등록. */
    private fun copyToPublicPicturesLegacy(
        src: String,
        relativePath: String,
        name: String
    ): Map<String, Any?> {
        val base = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_PICTURES
        )
        val sub = relativePath.removePrefix("Pictures/").removePrefix("Pictures")
        val dir = File(base, sub)
        if (!dir.exists()) dir.mkdirs()
        val existingFile = File(dir, name)
        if (existingFile.exists()) {
            val srcHash = hashSource(src)
            val destHash = try {
                hashStream(existingFile.inputStream())
            } catch (_: Exception) {
                null
            }
            if (srcHash != null && destHash != null &&
                srcHash.first == destHash.first && srcHash.second == destHash.second
            ) {
                return mapOf(
                    "uri" to Uri.fromFile(existingFile).toString(),
                    "name" to name,
                    "size" to srcHash.first,
                    "sha256" to srcHash.second,
                    "alreadyExists" to true,
                    "sameFile" to isSameSourceFile(src, Uri.fromFile(existingFile))
                )
            }
        }
        var finalName = name
        if (File(dir, finalName).exists()) {
            val dot = name.lastIndexOf('.')
            val stem = if (dot > 0) name.substring(0, dot) else name
            val ext = if (dot > 0) name.substring(dot) else ""
            var n = 1
            while (File(dir, "$stem ($n)$ext").exists()) n++
            finalName = "$stem ($n)$ext"
        }
        val temp = File(dir, ".$finalName.pinpiece-tmp")
        try {
            val input = openSource(src)
                ?: throw IllegalStateException("원본을 열 수 없어요: $name")
            val digest = MessageDigest.getInstance("SHA-256")
            var size = 0L
            input.use { ins ->
                FileOutputStream(temp).use { out ->
                    val buf = ByteArray(1024 * 1024)
                    while (true) {
                        val n = ins.read(buf)
                        if (n < 0) break
                        digest.update(buf, 0, n)
                        out.write(buf, 0, n)
                        size += n
                    }
                    out.flush()
                }
            }
            val sourceHash = sha256Hex(digest)
            val verify = hashStream(temp.inputStream())
            if (verify.second != sourceHash || verify.first != size) {
                throw IllegalStateException("복사본 검증 실패 (해시 불일치): $finalName")
            }
            val dest = File(dir, finalName)
            if (!temp.renameTo(dest)) {
                throw IllegalStateException("파일을 확정할 수 없어요: $finalName")
            }
            MediaScannerConnection.scanFile(
                this, arrayOf(dest.absolutePath), arrayOf(mimeOf(finalName)), null
            )
            return mapOf(
                "uri" to Uri.fromFile(dest).toString(),
                "name" to finalName,
                "size" to size,
                "sha256" to sourceHash,
                "alreadyExists" to false,
                "sameFile" to false
            )
        } catch (e: Exception) {
            try { temp.delete() } catch (_: Exception) {}
            if (isNoSpace(e)) throw IllegalStateException("저장 공간이 부족해요")
            throw e
        }
    }

    /**
     * SAF 폴더로 검증 복사: 이름 충돌 시 자동 리네이밍(덮어쓰기 없음),
     * 복사하며 SHA-256 계산 후 대상을 다시 읽어 대조한다.
     * 실패/불일치면 부분 문서를 지우고 예외를 던진다 (원본은 그대로).
     */
    private fun copyTo(src: String, destDirUri: Uri, name: String): Map<String, Any?> {
        // 같은 폴더에 같은 이름+같은 내용(해시)이 이미 있으면 건너뜀
        val treeId = DocumentsContract.getTreeDocumentId(destDirUri)
        val parentId = DocumentsContract.getDocumentId(destDirUri)
        val siblings = children(
            DocumentsContract.buildTreeDocumentUri(destDirUri.authority, treeId), parentId
        )
        siblings.firstOrNull { it.name == name }?.let { same ->
            val srcHash = hashSource(src)
            val destHash = hashUri(docUri(
                DocumentsContract.buildTreeDocumentUri(destDirUri.authority, treeId),
                same.docId
            ))
            if (srcHash != null && destHash != null &&
                srcHash.first == destHash.first && srcHash.second == destHash.second
            ) {
                val existingUri = docUri(
                    DocumentsContract.buildTreeDocumentUri(destDirUri.authority, treeId),
                    same.docId
                )
                return mapOf(
                    "uri" to existingUri.toString(),
                    "name" to name,
                    "size" to srcHash.first,
                    "sha256" to srcHash.second,
                    "alreadyExists" to true,
                    "sameFile" to isSameSourceFile(src, existingUri)
                )
            }
        }
        val finalName = uniqueName(destDirUri, name)
        val dest = DocumentsContract.createDocument(
            contentResolver, destDirUri, mimeOf(finalName), finalName
        ) ?: throw IllegalStateException("파일을 만들 수 없어요: $finalName")
        try {
            val input = if (src.startsWith("content://")) {
                contentResolver.openInputStream(Uri.parse(src))
            } else {
                File(src).inputStream()
            } ?: throw IllegalStateException("원본을 열 수 없어요: $name")
            val digest = MessageDigest.getInstance("SHA-256")
            var size = 0L
            input.use { ins ->
                val out = contentResolver.openOutputStream(dest)
                    ?: throw IllegalStateException("대상 파일에 쓸 수 없어요: $finalName")
                out.use {
                    val buf = ByteArray(1024 * 1024)
                    while (true) {
                        val n = ins.read(buf)
                        if (n < 0) break
                        digest.update(buf, 0, n)
                        it.write(buf, 0, n)
                        size += n
                    }
                    it.flush()
                }
            }
            val sourceHash = sha256Hex(digest)
            // 대상을 다시 읽어 검증
            val verifyDigest = MessageDigest.getInstance("SHA-256")
            var verifySize = 0L
            val verifyIn = contentResolver.openInputStream(dest)
                ?: throw IllegalStateException("복사본을 다시 읽을 수 없어요: $finalName")
            verifyIn.use { ins ->
                val buf = ByteArray(1024 * 1024)
                while (true) {
                    val n = ins.read(buf)
                    if (n < 0) break
                    verifyDigest.update(buf, 0, n)
                    verifySize += n
                }
            }
            if (sha256Hex(verifyDigest) != sourceHash || verifySize != size) {
                throw IllegalStateException("복사본 검증 실패 (해시 불일치): $finalName")
            }
            return mapOf(
                "uri" to dest.toString(),
                "name" to finalName,
                "size" to size,
                "sha256" to sourceHash,
                "alreadyExists" to false,
                "sameFile" to false
            )
        } catch (e: Exception) {
            try { DocumentsContract.deleteDocument(contentResolver, dest) } catch (_: Exception) {}
            if (isNoSpace(e)) throw IllegalStateException("저장 공간이 부족해요")
            throw e
        }
    }

    private fun moveTo(src: String, treeUri: Uri, destDirUri: Uri, name: String): Uri {
        if (src.startsWith("content://")) {
            val srcUri = Uri.parse(src)
            // 같은 트리 안이면 moveDocument, 이름 충돌 시 복사+삭제 경로 사용
            val finalName = uniqueName(destDirUri, name)
            if (finalName == name) {
                try {
                    val parentId = DocumentsContract.getDocumentId(srcUri)
                        .substringBeforeLast('/', "")
                    val moved = DocumentsContract.moveDocument(
                        contentResolver, srcUri,
                        docUri(treeUri, parentId), destDirUri
                    )
                    if (moved != null) return moved
                } catch (_: Exception) {
                }
            }
            val copied = copyTo(src, destDirUri, name)
            // 목적지 파일이 원본 그 자체면 지우지 않는다 (유일한 복사본 보호)
            if (copied["sameFile"] != true) {
                try {
                    DocumentsContract.deleteDocument(contentResolver, srcUri)
                } catch (_: Exception) {
                }
            }
            return Uri.parse(copied["uri"] as String)
        }
        val copied = copyTo(src, destDirUri, name)
        if (copied["sameFile"] != true) {
            try {
                File(src).delete()
            } catch (_: Exception) {
            }
        }
        return Uri.parse(copied["uri"] as String)
    }
}
