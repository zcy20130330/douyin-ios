package com.qinglan.chat.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import java.util.concurrent.Executors

private fun parseQrGroup(raw: String): String? {
    val patterns = listOf(
        Regex("""(?:group[_-]?(?:code|id)|groupCode|qun|gid)=(\d{5,})""", RegexOption.IGNORE_CASE),
        Regex("""group/(\d{5,})""")
    )
    patterns.forEach { m -> m.find(raw)?.let { return it.groupValues[1] } }
    return null
}

private fun parseQrPerson(raw: String): String? {
    if (parseQrGroup(raw) != null) return null
    val patterns = listOf(
        Regex("""(?:uin|qq|qq号)=(\d{5,})""", RegexOption.IGNORE_CASE),
        Regex("""card_type=(?:person|user)[^#]*?uin=(\d{5,})""", RegexOption.IGNORE_CASE)
    )
    patterns.forEach { m -> m.find(raw)?.let { return it.groupValues[1] } }
    val plain = raw.trim()
    if (plain.matches(Regex("""\d{5,12}"""))) return plain
    return null
}

@Composable
fun QRScannerScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    var scanned by remember { mutableStateOf<String?>(null) }
    var hasPermission by remember {
        mutableStateOf(
            ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
        )
    }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        hasPermission = granted
    }
    LaunchedEffect(Unit) {
        if (!hasPermission) permissionLauncher.launch(Manifest.permission.CAMERA)
    }

    Surface(color = Color.Black, modifier = Modifier.fillMaxSize()) {
        val result = scanned
        if (result != null) {
            val group = parseQrGroup(result)
            val person = parseQrPerson(result)
            Column(
                Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("扫一扫", fontWeight = FontWeight.SemiBold, fontSize = 19.sp, modifier = Modifier.weight(1f))
                    IconButton(onClick = onClose) { Icon(Icons.Filled.Close, contentDescription = "关闭") }
                }
                Spacer(Modifier.height(24.dp))
                Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f), modifier = Modifier.fillMaxWidth()) {
                    Text(result, fontSize = 14.sp, modifier = Modifier.padding(14.dp))
                }
                Spacer(Modifier.height(16.dp))
                if (group != null || person != null) {
                    val id = group ?: person
                    val isGroup = group != null
                    Button(
                        onClick = {
                            val scheme = "mqqapi://card/show_pslcard?src_type=internal&version=1&uin=$id&card_type=" +
                                (if (isGroup) "group" else "person")
                            try {
                                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(scheme)))
                            } catch (_: Exception) {
                                Toast.makeText(context, "未安装 QQ，已复制号码", Toast.LENGTH_SHORT).show()
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text(if (isGroup) "在 QQ 中查看群 $id" else "在 QQ 中查看 $id")
                    }
                    Spacer(Modifier.height(10.dp))
                }
                if (result.startsWith("http://", ignoreCase = true) || result.startsWith("https://", ignoreCase = true)) {
                    Button(
                        onClick = {
                            try {
                                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(result)))
                            } catch (_: Exception) {
                                Toast.makeText(context, "没有可用的浏览器", Toast.LENGTH_SHORT).show()
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) { Text("在浏览器中打开链接") }
                    Spacer(Modifier.height(10.dp))
                }
                OutlinedButton(
                    onClick = {
                        clipboard.setText(AnnotatedString(result))
                        Toast.makeText(context, "已复制内容", Toast.LENGTH_SHORT).show()
                    },
                    modifier = Modifier.fillMaxWidth()
                ) { Text("复制内容") }
                Spacer(Modifier.height(10.dp))
                OutlinedButton(onClick = { scanned = null }, modifier = Modifier.fillMaxWidth()) { Text("重新扫描") }
            }
            return@Surface
        }

        Box(Modifier.fillMaxSize()) {
            if (hasPermission) {
                QrCameraPreview(
                    onDecoded = { value ->
                        if (scanned == null) scanned = value
                    }
                )
            } else {
                Column(
                    Modifier.align(Alignment.Center).padding(24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text("需要相机权限才能扫码", color = Color.White, fontSize = 15.sp, textAlign = TextAlign.Center)
                    Spacer(Modifier.height(12.dp))
                    Button(onClick = { permissionLauncher.launch(Manifest.permission.CAMERA) }) { Text("授权相机") }
                }
            }

            // 顶部栏
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(onClick = onClose) {
                    Icon(Icons.Filled.Close, contentDescription = "关闭", tint = Color.White)
                }
                Text("扫一扫", color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
            }

            // 扫描框
            Box(
                Modifier.align(Alignment.Center).size(240.dp)
                    .background(Color.White.copy(alpha = 0.12f), RoundedCornerShape(18.dp))
            )
            Text(
                "将二维码放入框内，即可自动扫描",
                color = Color.White.copy(alpha = 0.9f),
                fontSize = 13.sp,
                modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 72.dp)
            )
        }
    }
}

@Composable
private fun QrCameraPreview(onDecoded: (String) -> Unit) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val executor = remember { Executors.newSingleThreadExecutor() }
    var active by remember { mutableStateOf(true) }
    DisposableEffect(Unit) {
        onDispose {
            active = false
            executor.shutdown()
        }
    }
    AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { ctx ->
            val previewView = PreviewView(ctx)
            val future = ProcessCameraProvider.getInstance(ctx)
            future.addListener({
                if (!active) return@addListener
                try {
                    val provider = future.get()
                    val preview = Preview.Builder().build()
                    preview.setSurfaceProvider(previewView.surfaceProvider)
                    val analysis = ImageAnalysis.Builder()
                        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                        .build()
                    analysis.setAnalyzer(executor) { image ->
                        if (!active) {
                            image.close()
                            return@setAnalyzer
                        }
                        try {
                            decodeQr(image)?.let { text ->
                                if (active) {
                                    active = false
                                    previewView.post { onDecoded(text) }
                                }
                            }
                        } catch (_: Exception) {
                        } finally {
                            image.close()
                        }
                    }
                    provider.unbindAll()
                    provider.bindToLifecycle(
                        lifecycleOwner,
                        CameraSelector.DEFAULT_BACK_CAMERA,
                        preview,
                        analysis
                    )
                } catch (_: Exception) {
                }
            }, ContextCompat.getMainExecutor(ctx))
            previewView
        }
    )
}

private fun decodeQr(image: ImageProxy): String? {
    val plane = image.planes.firstOrNull() ?: return null
    val buffer = plane.buffer
    val width = image.width
    val height = image.height
    val data = ByteArray(width * height)
    val rowStride = plane.rowStride
    val pixelStride = plane.pixelStride
    buffer.rewind()
    if (pixelStride == 1) {
        var offset = 0
        for (row in 0 until height) {
            buffer.position(row * rowStride)
            val len = minOf(width, buffer.remaining())
            buffer.get(data, offset, len)
            offset += width
        }
    } else {
        for (row in 0 until height) {
            for (col in 0 until width) {
                val idx = row * rowStride + col * pixelStride
                if (idx < buffer.limit()) data[row * width + col] = buffer.get(idx)
            }
        }
    }
    val source = PlanarYUVLuminanceSource(data, width, height, 0, 0, width, height, false)
    val bitmap = BinaryBitmap(HybridBinarizer(source))
    val reader = MultiFormatReader()
    val hints = mapOf(
        DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE),
        DecodeHintType.TRY_HARDER to true
    )
    return try {
        reader.decode(bitmap, hints).text
    } catch (_: Exception) { null } finally { reader.reset() }
}