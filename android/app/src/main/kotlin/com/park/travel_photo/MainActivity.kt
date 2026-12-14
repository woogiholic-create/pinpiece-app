package com.park.travel_photo

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.ExifInterface
import android.provider.MediaStore
import android.graphics.Bitmap
import android.graphics.BitmapFactory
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
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null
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
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                    addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                    )
                }
                startActivityForResult(intent, pickFolderRequest)
            }
            "savedFolder" -> result.success(savedFolderInfo())
            "hasMediaLocation" -> result.success(hasMediaLocation())
            "ensureMediaLocation" -> ensureMediaLocation(result)
            "readExif" -> async(result) { readExif(Uri.parse(call.argument<String>("uri"))) }
            "listPhotos" -> async(result) { listPhotos(Uri.parse(call.argument<String>("treeUri"))) }
            "readHead" -> async(result) {
                readHead(Uri.parse(call.argument<String>("uri")), call.argument<Int>("maxBytes") ?: 524288)
            }
            "thumbnail" -> async(result) { thumbnail(Uri.parse(call.argument<String>("uri"))) }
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
        if (requestCode != pickFolderRequest) return
        val result = pendingPick ?: return
        pendingPick = null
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
        prefs().edit().putString("treeUri", uri.toString()).putString("treeName", name).apply()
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
        if (requestCode != mediaLocationRequest) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermission?.success(granted)
        pendingPermission = null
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

    private fun savedFolderInfo(): Map<String, Any?>? {
        val uriStr = prefs().getString("treeUri", null) ?: return null
        val uri = Uri.parse(uriStr)
        val granted = contentResolver.persistedUriPermissions.any {
            it.uri == uri && it.isReadPermission && it.isWritePermission
        }
        if (!granted) return null
        return mapOf(
            "treeUri" to uriStr,
            "name" to (prefs().getString("treeName", null) ?: docName(treeDocUri(uri)) ?: "지정 폴더")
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

    private fun thumbnail(uri: Uri): String? {
        val dir = File(cacheDir, "thumbs").apply { mkdirs() }
        val file = File(dir, uri.toString().hashCode().toString() + ".jpg")
        if (file.exists() && file.length() > 0) return file.absolutePath
        var bmp: Bitmap? = null
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                bmp = contentResolver.loadThumbnail(uri, Size(320, 320), null)
            } catch (_: Exception) {
            }
        }
        if (bmp == null) {
            try {
                contentResolver.openInputStream(uri)?.use { input ->
                    val opts = BitmapFactory.Options().apply { inSampleSize = 8 }
                    bmp = BitmapFactory.decodeStream(input, null, opts)
                }
            } catch (_: Exception) {
            }
        }
        val b = bmp ?: return null
        FileOutputStream(file).use { b.compress(Bitmap.CompressFormat.JPEG, 80, it) }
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
