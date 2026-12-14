package com.example.ui.community

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.ui.components.NeoBrutalistPressBox
import com.example.ui.components.neoPaperSurfaceColor
import com.example.ui.theme.IosBlue

private val COMMUNITY_CATEGORIES = listOf(
    "Tất cả", "Tiên hiệp", "Sách kỹ năng", "Sách văn học", "Sách lịch sử",
    "Sách chữa lành", "Sách khoa học", "Sách Self-help"
)

/** Mục "Thư viện cộng đồng" trong màn WDE: mới dựng giao diện khối nổi, chưa có chức năng. */
@Composable
fun CommunityLibraryScreen(modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onSurface
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        modifier = modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            NeoBrutalistPressBox(
                onClick = {},
                isPill = true,
                contentAlignment = Alignment.CenterStart,
                modifier = Modifier.weight(1f).height(46.dp)
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Icon(Icons.Rounded.Search, contentDescription = null, tint = muted, modifier = Modifier.size(18.dp))
                    Text("Tìm tên sách", fontSize = 13.sp, color = muted)
                }
            }
            NeoBrutalistPressBox(onClick = {}, isCircle = true, modifier = Modifier.size(46.dp)) {
                Icon(Icons.Rounded.Link, contentDescription = "Quản lý nguồn", tint = ink, modifier = Modifier.size(20.dp))
            }
        }
        LazyRow(
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            contentPadding = PaddingValues(end = 4.dp, bottom = 4.dp)
        ) {
            items(COMMUNITY_CATEGORIES) { label ->
                val selected = label == "Tất cả"
                NeoBrutalistPressBox(
                    onClick = {},
                    isPill = true,
                    containerColor = if (selected) IosBlue else neoPaperSurfaceColor(),
                    modifier = Modifier.height(36.dp)
                ) {
                    Text(
                        label,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.ExtraBold,
                        color = if (selected) Color.White else ink,
                        modifier = Modifier.padding(horizontal = 14.dp)
                    )
                }
            }
        }
        NeoBrutalistPressBox(onClick = {}, cornerRadius = 18.dp, modifier = Modifier.fillMaxWidth()) {
            Box(modifier = Modifier.fillMaxWidth().padding(vertical = 28.dp), contentAlignment = Alignment.Center) {
                Text("Chưa có sách.", fontSize = 13.sp, color = muted)
            }
        }
    }
}
