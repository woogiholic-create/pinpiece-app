package com.park.travel_photo

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.media.ExifInterface
import android.provider.MediaStore
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.util.Size
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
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
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickDest: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingPhotoPermission: MethodChannel.Result? = null
    private val io = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result -> handle(call, result) }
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
            "hasMediaLocation" -> result.success(hasMediaLocation())
            "ensureMediaLocation" -> ensureMediaLocation(result)
            "hasPhotoAccess" -> result.success(hasPhotoAccess())
            "ensurePhotoAccess" -> ensurePhotoAccess(result)
            "listAlbums" -> async(result) { listAlbums() }
            "listAlbumPhotos" -> async(result) {
                listAlbumPhotos(call.argument<List<String>>("albumIds") ?: emptyList())
            }
            "deleteOriginal" -> async(result) {
                deleteOriginal(call.argument<String>("uri"))
            }
            "readExif" -> async(result) { readExif(Uri.parse(call.argument<String>("uri"))) }
            "listPhotos" -> async(result) { listPhotos(Uri.parse(call.argument<String>("treeUri"))) }
            "readHead" -> async(result) {
                readHead(Uri.parse(call.argument<String>("uri")), call.argument<Int>("maxBytes") ?: 524288)
            }
            "thumbnail" -> async(result) {
                thumbnail(
                    Uri.parse(call.argument<String>("uri")),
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
                ).toString()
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
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            mediaLocationRequest -> {
                pendingPermission?.success(granted)
                pendingPermission = null
            }
            photoAccessRequest -> {
                pendingPhotoPermission?.success(granted)
                pendingPhotoPermission = null
            }
        }
    }

    /** 앨범(MediaStore) 사진 접근 권한. API 33+ READ_MEDIA_IMAGES, 이하 READ_EXTERNAL_STORAGE. */
    private fun hasPhotoAccess(): Boolean {
        if (Build.VERSION.SDK_INT < 23) return true
        val permission = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_IMAGES
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    }

    private fun ensurePhotoAccess(result: MethodChannel.Result) {
        if (hasPhotoAccess()) {
            result.success(true)
            return
        }
        // ensureMediaLocation과 동시에 호출되지 않으며, 별도 request code/pending으로 분리됨
        pendingPhotoPermission = result
        val permission = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_IMAGES
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        requestPermissions(arrayOf(permission), photoAccessRequest)
    }

    /**
     * MediaStore 이미지 전체를 BUCKET(앨범)별로 그룹핑.
     * coverUri/latest는 앨범 내 가장 최근(DATE_TAKEN, 없으면 DATE_MODIFIED) 사진 기준.
     * 권한이 없으면 빈 리스트.
     */
    private fun listAlbums(): List<Map<String, Any?>> {
        if (!hasPhotoAccess()) return emptyList()
        class Album(
            val id: String,
            var name: String,
            var count: Int,
            var coverId: Long,
            var latest: Long
        )
        val albums = LinkedHashMap<String, Album>()
        val cols = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.BUCKET_ID,
            MediaStore.Images.Media.BUCKET_DISPLAY_NAME,
            MediaStore.Images.Media.DATE_TAKEN,
            MediaStore.Images.Media.DATE_MODIFIED
        )
        try {
            contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI, cols, null, null, null
            )?.use { c ->
                val idIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                val bucketIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_ID)
                val nameIdx =
                    c.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
                val takenIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_TAKEN)
                val modifiedIdx =
                    c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
                while (c.moveToNext()) {
                    val bucketId = if (c.isNull(bucketIdx)) "" else c.getLong(bucketIdx).toString()
                    val photoId = c.getLong(idIdx)
                    val taken = if (c.isNull(takenIdx)) 0L else c.getLong(takenIdx)
                    // DATE_MODIFIED는 초 단위 → ms로 변환
                    val modifiedMs =
                        if (c.isNull(modifiedIdx)) 0L else c.getLong(modifiedIdx) * 1000L
                    val ts = if (taken > 0L) taken else modifiedMs
                    val album = albums.getOrPut(bucketId) {
                        Album(
                            id = bucketId,
                            name = c.getString(nameIdx) ?: "",
                            count = 0,
                            coverId = photoId,
                            latest = ts
                        )
                    }
                    album.count++
                    if (album.name.isEmpty()) album.name = c.getString(nameIdx) ?: ""
                    if (ts >= album.latest) {
                        album.latest = ts
                        album.coverId = photoId
                    }
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }
        return albums.values
            .sortedByDescending { it.count }
            .map { album ->
                mapOf<String, Any?>(
                    "id" to album.id,
                    "name" to album.name,
                    "count" to album.count,
                    "coverUri" to ContentUris.withAppendedId(
                        MediaStore.Images.Media.EXTERNAL_CONTENT_URI, album.coverId
                    ).toString(),
                    "latest" to album.latest
                )
            }
    }

    /**
     * 선택한 앨범들의 사진 목록. DATE_TAKEN 내림차순, 최대 3000장.
     * taken은 DATE_TAKEN(ms), 없으면 0. modified는 DATE_MODIFIED를 ms로 변환.
     */
    private fun listAlbumPhotos(albumIds: List<String>): List<Map<String, Any?>> {
        if (!hasPhotoAccess() || albumIds.isEmpty()) return emptyList()
        val cols = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.DATE_MODIFIED,
            MediaStore.Images.Media.DATE_TAKEN,
            MediaStore.Images.Media.BUCKET_ID
        )
        val placeholders = albumIds.joinToString(",") { "?" }
        val selection = "${MediaStore.Images.Media.BUCKET_ID} IN ($placeholders)"
        val sortOrder = "${MediaStore.Images.Media.DATE_TAKEN} DESC"
        val out = mutableListOf<Map<String, Any?>>()
        try {
            contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                cols,
                selection,
                albumIds.toTypedArray(),
                sortOrder
            )?.use { c ->
                val idIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                val nameIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                val modifiedIdx =
                    c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
                val takenIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_TAKEN)
                val bucketIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_ID)
                while (c.moveToNext() && out.size < 3000) {
                    val photoId = c.getLong(idIdx)
                    out.add(
                        mapOf<String, Any?>(
                            "uri" to ContentUris.withAppendedId(
                                MediaStore.Images.Media.EXTERNAL_CONTENT_URI, photoId
                            ).toString(),
                            "name" to (c.getString(nameIdx) ?: ""),
                            "modified" to
                                if (c.isNull(modifiedIdx)) 0L else c.getLong(modifiedIdx) * 1000L,
                            "taken" to if (c.isNull(takenIdx)) 0L else c.getLong(takenIdx),
                            "albumId" to
                                if (c.isNull(bucketIdx)) "" else c.getLong(bucketIdx).toString()
                        )
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }
        return out
    }

    /**
     * 원본 삭제 시도 (이동 모드에서 복사 후 호출).
     * Android 11+에서 다른 앱 소유 미디어는 사용자 동의(RecoverableSecurityException)가
     * 필요할 수 있으며, 그 경우 false를 반환합니다.
     */
    private fun deleteOriginal(uriStr: String?): Boolean {
        if (uriStr.isNullOrEmpty()) return false
        return try {
            contentResolver.delete(Uri.parse(uriStr), null, null) > 0
        } catch (_: Exception) {
            false
        }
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
        if (lat == null || date == null) tryParse(uri)
        return mapOf("lat" to lat, "lng" to lng, "date" to date)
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

    private data class Child(val docId: String, val name: String, val mime: String, val modified: Long)

    private fun children(treeUri: Uri, parentDocId: String): List<Child> {
        val out = mutableListOf<Child>()
        val cols = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED
        )
        contentResolver.query(childrenUri(treeUri, parentDocId), cols, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                out.add(
                    Child(
                        c.getString(0) ?: continue,
                        c.getString(1) ?: "",
                        c.getString(2) ?: "",
                        if (c.isNull(3)) 0L else c.getLong(3)
                    )
                )
            }
        }
        return out
    }

    private fun listPhotos(treeUri: Uri): List<Map<String, Any?>> {
        val exts = listOf(".jpg", ".jpeg", ".png", ".heic", ".heif", ".webp")
        val skipDirs = setOf("여행사진", "TravelPhotos", "旅行写真")
        val out = mutableListOf<Map<String, Any?>>()
        fun walk(docId: String) {
            if (out.size >= 500) return
            for (child in children(treeUri, docId)) {
                if (out.size >= 500) return
                if (child.mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (child.name !in skipDirs) walk(child.docId)
                } else if (child.mime.startsWith("image/") ||
                    exts.any { child.name.lowercase().endsWith(it) }
                ) {
                    out.add(
                        mapOf(
                            "uri" to docUri(treeUri, child.docId).toString(),
                            "name" to child.name,
                            "modified" to child.modified
                        )
                    )
                }
            }
        }
        walk(DocumentsContract.getTreeDocumentId(treeUri))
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
     */
    private fun thumbnail(uri: Uri, size: Int): String? {
        val target = size.coerceIn(160, 2560)
        val dir = File(cacheDir, "thumbs_v2").apply { mkdirs() }
        val file = File(dir, uri.toString().hashCode().toString() + "_" + target + ".jpg")
        if (file.exists() && file.length() > 0) return file.absolutePath
        var bmp: Bitmap? = null
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                val thumb = contentResolver.loadThumbnail(uri, Size(target, target), null)
                // SAF 문서 URI는 요청 크기와 무관하게 작은 내장 썸네일(160~320px)이
                // 돌아오는 경우가 많다. 목표보다 한참 작으면 버리고 원본을 디코딩한다.
                if (maxOf(thumb.width, thumb.height) >= target * 3 / 4) {
                    bmp = thumb
                }
            } catch (_: Exception) {
            }
        }
        if (bmp == null) {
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
        val b = bmp ?: return null
        val quality = if (target > 640) 92 else 88
        FileOutputStream(file).use { b.compress(Bitmap.CompressFormat.JPEG, quality, it) }
        return file.absolutePath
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
        else -> "image/jpeg"
    }

    private fun copyTo(src: String, destDirUri: Uri, name: String): Uri {
        val finalName = uniqueName(destDirUri, name)
        val dest = DocumentsContract.createDocument(
            contentResolver, destDirUri, mimeOf(finalName), finalName
        ) ?: throw IllegalStateException("파일을 만들 수 없어요: $finalName")
        val input = if (src.startsWith("content://")) {
            contentResolver.openInputStream(Uri.parse(src))
        } else {
            File(src).inputStream()
        } ?: throw IllegalStateException("원본을 열 수 없어요: $name")
        input.use { ins ->
            contentResolver.openOutputStream(dest)?.use { out -> ins.copyTo(out) }
                ?: throw IllegalStateException("대상 파일에 쓸 수 없어요: $finalName")
        }
        return dest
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
            try {
                DocumentsContract.deleteDocument(contentResolver, srcUri)
            } catch (_: Exception) {
            }
            return copied
        }
        val copied = copyTo(src, destDirUri, name)
        try {
            File(src).delete()
        } catch (_: Exception) {
        }
        return copied
    }
}
