package com.example.ui.community

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import com.example.data.LibraryBook
import com.example.data.LibraryManager
import com.example.ui.components.IosFloatingDialog
import com.example.ui.components.NeoBrutalistPressBox
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

/** Bảng chọn cách chia sẻ một cuốn sách: gửi file qua app khác, hoặc kho cộng đồng (đang phát triển). */
@Composable
fun ShareOptionsDialog(book: LibraryBook, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }

    IosFloatingDialog(onDismissRequest = { if (!busy) onDismiss() }) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text("Chia sẻ sách", fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = MaterialTheme.colorScheme.onSurface)
            Text(
                book.title,
                fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            ShareOption(
                title = if (busy) "Đang chuẩn bị file…" else "Gửi cho bạn bè",
                note = "Zalo, Bluetooth, tin nhắn, email…",
                tag = "share_option_send"
            ) {
                if (!busy) {
                    busy = true
                    scope.launch {
                        val ok = sendBookFile(context, book)
                        busy = false
                        if (!ok) Toast.makeText(context, "Không chia sẻ được file sách này.", Toast.LENGTH_SHORT).show()
                        onDismiss()
                    }
                }
            }
            ShareOption(
                title = "Gửi lên kho sách cộng đồng",
                note = "(đang phát triển)",
                tag = "share_option_community"
            ) {}
        }
    }
}

@Composable
private fun ShareOption(title: String, note: String, tag: String, onClick: () -> Unit) {
    NeoBrutalistPressBox(
        onClick = onClick,
        cornerRadius = 16.dp,
        contentAlignment = Alignment.CenterStart,
        modifier = Modifier.fillMaxWidth().testTag(tag)
    ) {
        Column(modifier = Modifier.fillMaxWidth().padding(14.dp)) {
            Text(title, fontSize = 14.sp, fontWeight = FontWeight.ExtraBold, color = MaterialTheme.colorScheme.onSurface)
            Text(note, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

/** Chép file sách ra cache với tên dễ đọc rồi mở bảng chia sẻ của Android. */
private suspend fun sendBookFile(context: Context, book: LibraryBook): Boolean = runCatching {
    val (copy, mime) = withContext(Dispatchers.IO) {
        val spec = LibraryManager(context.applicationContext).resolveExportableBookFile(book)
            ?: error("Không tìm thấy file sách")
        val dir = File(context.cacheDir, "share").apply { deleteRecursively(); mkdirs() }
        val name = spec.suggestedFileName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
        spec.file.copyTo(File(dir, name), overwrite = true) to spec.mimeType
    }
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", copy)
    val send = Intent(Intent.ACTION_SEND).apply {
        type = mime
        putExtra(Intent.EXTRA_STREAM, uri)
        clipData = ClipData.newRawUri(copy.name, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(send, "Chia sẻ sách"))
}.isSuccess
