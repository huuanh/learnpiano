# Mây Piano

Ứng dụng chơi và học piano trên Mac, iPhone và iPad. Kết nối đàn qua USB MIDI, tập từng tay theo phím sáng, xem gợi ý ngón tay, thu MIDI và xuất video hướng dẫn MP4.

[Thư viện 56 bài tập theo 5 cấp độ](Songbook/README.md) có 30 bài tập nhạc Việt. Dùng bộ lọc **Vừa 61 phím** khi chơi trên Nektar Impact GX61. Với đàn có tiếng riêng như Roland LX706, kiểm tra cài đặt âm thanh để tránh nghe tiếng đàn hai lần.

## iPhone và iPad · 0.8.0

1. Mở [MayPiano.xcodeproj](MayPiano.xcodeproj) trong Xcode. Giữ nguyên các thư mục Sources, Mobile và Songbook cạnh dự án.
2. Chọn scheme **MayPiano** và một máy ảo chạy iOS hoặc iPadOS 17 trở lên, rồi nhấn **⌘R**.
3. Khi chạy trên máy thật, chọn **Signing & Capabilities → Team** và đổi Bundle Identifier nếu cần.

[Hướng dẫn sử dụng trên iPhone và iPad](Mobile/README.md) mô tả bàn phím cảm ứng, nhập bản nhạc và xuất video. Chạy `bash Packaging/ios-project.sh` để tạo gói mã nguồn riêng cho iOS trong `dist/`.

## macOS · 0.7.2

Cần macOS 14 trở lên và bộ công cụ biên dịch Swift, C++ của Xcode. Từ thư mục gốc, chạy trên Mac Apple Silicon:

```sh
bash build.sh
open "May Piano.app"
```

Dùng `bash build.sh --universal` để tạo ứng dụng cho cả Intel và Apple Silicon. Chạy `bash package.sh` để tạo PKG và DMG cục bộ trong `dist/`.

## Kiểm thử trên Mac Apple Silicon

Sau khi build, chạy `bash test.sh --bundled` để kiểm tra cả thư viện MIDI trong ứng dụng. Dùng `bash test.sh` để kiểm tra trực tiếp từ mã nguồn. Các bài kiểm tra mặc định dùng dữ liệu mẫu trong Design và Songbook.

Nhận dạng nâng cao trên Mac dùng [Audiveris](https://github.com/Audiveris/audiveris) cài riêng. Để kiểm thử với `bash test.sh --audiveris`, đặt ứng dụng tại `Tools/Audiveris.app`. Bản thu cá nhân và công cụ ngoài không được lưu trong Git.

## Tài nguyên

- [Nguồn bài tập và phạm vi sử dụng](Songbook/README.md#nguồn-và-phạm-vi). Các đoạn trích dành cho luyện tập cá nhân. Hãy kiểm tra quyền sử dụng từng tác phẩm và bản phối trước khi phát hành video.
- [Mẫu tiếng Salamander Grand Piano V3](Mobile/Piano/Credits.txt) của Alexander Holm được dùng trên iOS theo [CC BY 3.0](Mobile/Piano/LICENSE.txt).
