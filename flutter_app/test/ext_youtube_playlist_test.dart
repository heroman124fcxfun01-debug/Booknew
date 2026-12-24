import 'dart:convert';

import 'package:booknew/features/extensions/data/ext_youtube.dart';
import 'package:flutter_test/flutter_test.dart';

// Mẫu dữ liệu playlist YouTube: kiểu cũ (playlistVideoRenderer) và kiểu mới từ
// 6/2026 (lockupViewModel + continuationItemViewModel), gồm cả trang kế tiếp.
const _old = r'''{"contents":{"twoColumnBrowseResultsRenderer":{"tabs":[{"tabRenderer":{"content":{"sectionListRenderer":{"contents":[{"itemSectionRenderer":{"contents":[{"playlistVideoListRenderer":{"contents":[{"playlistVideoRenderer":{"videoId":"aaaaaaaaaaa","title":{"runs":[{"text":"Tập "},{"text":"1"}]},"lengthSeconds":"125","isPlayable":true}},{"playlistVideoRenderer":{"videoId":"bbbbbbbbbbb","title":{"simpleText":"Tập 2"},"lengthText":{"simpleText":"1:02:03"}}},{"playlistVideoRenderer":{"videoId":"ccccccccccc","title":{"runs":[{"text":"[Private video]"}]},"isPlayable":false}},{"continuationItemRenderer":{"continuationEndpoint":{"continuationCommand":{"token":"TOKEN-OLD"}}}}]}}]}}]}}}}]}}}''';
const _new = r'''{"contents":{"twoColumnBrowseResultsRenderer":{"tabs":[{"tabRenderer":{"content":{"sectionListRenderer":{"contents":[{"itemSectionRenderer":{"contents":[{"lockupViewModel":{"contentId":"ddddddddddd","metadata":{"lockupMetadataViewModel":{"title":{"content":"Chương 1"}}},"contentType":"LOCKUP_CONTENT_TYPE_VIDEO","contentImage":{"thumbnailViewModel":{"image":{"sources":[{"url":"https://i.ytimg.com/vi/ddddddddddd/hq.jpg"}]},"overlays":[{"thumbnailBottomOverlayViewModel":{"badges":[{"thumbnailBadgeViewModel":{"text":"12:34"}}]}}]}}}},{"lockupViewModel":{"contentId":"eeeeeeeeeee","metadata":{"lockupMetadataViewModel":{"title":{"content":"[Video riêng tư]"}}},"contentType":"LOCKUP_CONTENT_TYPE_VIDEO"}},{"lockupViewModel":{"contentId":"ggggggggggg","metadata":{"lockupMetadataViewModel":{"title":{"content":"[Audio] Chương 2"}}}}},{"continuationItemViewModel":{"continuationEndpoint":{"commandExecutorCommand":{"commands":[{"continuationCommand":{"token":"TOKEN-NEW"}}]}}}}]}}]}}}}],"secondaryContents":{"x":{"lockupViewModel":{"contentId":"zzzzzzzzzzz","metadata":{"lockupMetadataViewModel":{"title":{"content":"Video gợi ý bên cột"}}},"contentType":"LOCKUP_CONTENT_TYPE_VIDEO"}}}}}}''';
const _cont = r'''{"onResponseReceivedActions":[{"appendContinuationItemsAction":{"continuationItems":[{"lockupViewModel":{"contentId":"fffffffffff","metadata":{"lockupMetadataViewModel":{"title":{"content":"Chương 3"}}},"contentType":"LOCKUP_CONTENT_TYPE_VIDEO","contentImage":{"thumbnailViewModel":{"image":{"sources":[{"url":"https://i.ytimg.com/vi/fffffffffff/hq.jpg"}]},"overlays":[{"thumbnailBottomOverlayViewModel":{"badges":[{"thumbnailBadgeViewModel":{"text":"1:05:09"}}]}}]}}}},{"continuationItemViewModel":{"onVisible":{"innertubeCommand":{"commandExecutorCommand":{"commands":[{"continuationCommand":{"token":"TOKEN-3"}}]}}}}}]}}]}''';
const _html =
    r'''<html><script>var x = 1;</script><script nonce="q">var ytInitialData = {"a": "}{ \" q ", "b": [1, {"c": 2}], "t": "x"};</script><script>other()</script>''';
const _html2 = r'''<script>window["ytInitialData"] = {"k":{"z":[1,2,3]}};</script>''';

List<Object?> _names(List<Map<String, dynamic>> out) =>
    [for (final m in out) m['name']];
List<Object?> _times(List<Map<String, dynamic>> out) =>
    [for (final m in out) m['description']];

void main() {
  test('playlist kiểu cũ: lấy tên và thời lượng, bỏ video riêng tư, có mã trang kế', () {
    final out = <Map<String, dynamic>>[];
    final next = ExtYoutube.collectPlaylist(jsonDecode(_old), out, <String>{});
    expect(_names(out), ['Tập 1', 'Tập 2']);
    expect(_times(out), ['2:05', '1:02:03']);
    expect(out.first['url'], 'https://www.youtube.com/watch?v=aaaaaaaaaaa');
    expect(next, 'TOKEN-OLD');
  });

  test('playlist kiểu mới (lockupViewModel): đọc cột chính, bỏ video gợi ý cột bên', () {
    final out = <Map<String, dynamic>>[];
    final next = ExtYoutube.collectPlaylist(jsonDecode(_new), out, <String>{});
    expect(_names(out), ['Chương 1', '[Audio] Chương 2']);
    expect(_times(out), ['12:34', '']);
    expect(out.first['url'], 'https://www.youtube.com/watch?v=ddddddddddd');
    expect(next, 'TOKEN-NEW');
  });

  test('trang kế tiếp nối thêm video, không trùng khi đọc lại', () {
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    ExtYoutube.collectPlaylist(jsonDecode(_new), out, seen);
    final next = ExtYoutube.collectPlaylist(jsonDecode(_cont), out, seen);
    expect(_names(out), ['Chương 1', '[Audio] Chương 2', 'Chương 3']);
    expect(out.last['description'], '1:05:09');
    expect(next, 'TOKEN-3');
    ExtYoutube.collectPlaylist(jsonDecode(_cont), out, seen);
    expect(out.length, 3);
  });

  test('khung lạ không có cột chính thì vẫn đọc cả dữ liệu', () {
    final out = <Map<String, dynamic>>[];
    final data = {
      'foo': [
        {
          'lockupViewModel': {
            'contentId': 'hhhhhhhhhhh',
            'metadata': {
              'lockupMetadataViewModel': {
                'title': {'content': 'Khung lạ'},
              },
            },
          },
        },
      ],
    };
    final next = ExtYoutube.collectPlaylist(data, out, <String>{});
    expect(_names(out), ['Khung lạ']);
    expect(next, isNull);
  });

  test('tách ytInitialData khỏi mã trang, kể cả có ngoặc nhọn trong chuỗi', () {
    expect(ExtYoutube.jsonAfter(_html, 'ytInitialData'), {
      'a': '}{ " q ',
      'b': [1, {'c': 2}],
      't': 'x',
    });
    expect(ExtYoutube.jsonAfter(_html2, 'ytInitialData'), {
      'k': {
        'z': [1, 2, 3],
      },
    });
    expect(ExtYoutube.jsonAfter('<p>không có gì</p>', 'ytInitialData'), isNull);
  });
}
