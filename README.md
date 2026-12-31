# Mây Piano

Ứng dụng chơi và học piano trên Mac, iPhone và iPad. Kết nối đàn qua USB MIDI, tập từng tay theo phím sáng, xem gợi ý ngón tay, thu MIDI và xuất video hướng dẫn MP4.

[Thư viện 91 bài tập theo 5 cấp độ](Songbook/README.md) có 60 bài tập nhạc Việt. Chọn **Học đàn → Bản nhạc → Thể loại → Nhạc Trịnh** để học 5 ca khúc trọn bài. Chọn một ca khúc để xem đủ 5 mức. Dùng **Tập từng đoạn** để tách khổ, điệp khúc và phần kết. Dùng bộ lọc **Vừa 61 phím** khi chơi trên Nektar Impact GX61. Với đàn có tiếng riêng như Roland LX706, kiểm tra cài đặt âm thanh để tránh nghe tiếng đàn hai lần.

## Mã dùng chung từ 0.9.3

[Lõi C++17](Core/MayCore.h) xử lý sự kiện MIDI, ghép nốt, phân tay, chọn ngón, nhận diện bước tập, chấm điểm và tự đệm cho macOS, iOS/iPadOS và Android. Swift và Java giữ phần giao diện, lưu tiến độ, kết nối thiết bị và phát âm thanh. [Kiến trúc và kiểm thử](Core/README.md).

## Android · Bản thử nghiệm 0.9.8

Chạy `bash Android/build.sh` để tạo APK cài thử từ Android 8.0. Xem [tính năng và hướng dẫn build](Android/README.md).

## iPhone và iPad · 0.9.8

1. Mở [MayPiano.xcodeproj](MayPiano.xcodeproj) trong Xcode. Giữ nguyên `Signing.xcconfig` và các thư mục Core, Sources, Mobile và Songbook cạnh dự án.
2. Chọn scheme **MayPiano** và một máy ảo chạy iOS hoặc iPadOS 17 trở lên, rồi nhấn **⌘R**.
3. Khi chạy trên máy thật, tạo `Signing.local.xcconfig` cạnh `Signing.xcconfig` và thêm dòng `DEVELOPMENT_TEAM = YOUR_TEAM_ID` với mã Team của bạn. Git và gói dự án iOS bỏ qua file cục bộ này. Bạn cũng có thể chọn **Signing & Capabilities → Team** trong Xcode và đổi Bundle Identifier nếu cần.

[Hướng dẫn sử dụng trên iPhone và iPad](Mobile/README.md) mô tả bàn phím cảm ứng, nhập bản nhạc và xuất video. Chạy `bash Packaging/ios-project.sh` để tạo gói mã nguồn riêng cho iOS trong `dist/`.

## macOS · 0.9.8

Cần macOS 14 trở lên và bộ công cụ biên dịch Swift, C++ của Xcode. Từ thư mục gốc, chạy trên Mac Apple Silicon:

```sh
bash build.sh
open "May Piano.app"
```

Dùng `bash build.sh --universal` để tạo ứng dụng cho cả Intel và Apple Silicon. Chạy `bash package.sh` để tạo PKG và DMG cục bộ trong `dist/`. Sau khi đóng gói, `dist/May Piano.app` trỏ đến `May Piano.app` ở thư mục gốc để cả hai đường dẫn luôn mở cùng một bản.

## Luyện từng tay

Mở **Trợ tập** khi đang tập. Thử **Cát bụi**, chọn **Tập từng đoạn → Lượt 2 · Khổ 1** rồi chọn **Tự đệm → Tôi chơi phải · Mây đệm trái**.

- **Tự đệm** chơi phần còn lại sau khi bạn bấm đủ các nốt của bước hiện tại. Mây dùng tốc độ bạn chọn cho bước đầu, sau đó ước lượng nhịp từ các lần nhấn đúng và trường độ trong bản nhạc. Khi bạn chơi chậm, các nốt đệm giãn ra. Khi chơi quá nhanh, Mây ưu tiên nốt đầu, bass và hợp âm, có thể lược nốt rải. Mây chờ ở bước tiếp theo khi bạn ngừng chơi. Sau khoảng nghỉ dài, Mây lấy lại tốc độ đã chọn. Nếu bạn đổi tốc độ đột ngột, cụm đầu có thể hụt nốt cuối. Nếu phần đệm vào trước, bạn có thể chọn **Nghe đệm lấy đà**. Chỉ nốt của bạn được tính điểm. Tính năng cần bật tiếng và đoạn tập có nốt của cả hai tay.
- **Âm lượng đệm** cho phép đổi riêng lực phát nốt đệm từ 0 đến 100%, mặc định 75%. Chọn 0% để tắt tiếng đệm. Mức mới áp dụng từ nốt tiếp theo. Khi lặp A–B liên tục, phần đệm giữ nhịp đã đo từ vòng trước. Khoảng nghỉ dài đưa nhịp về tốc độ đã chọn.
- **Nối ngón** hoạt động tự động. Sau khi bấm đủ nốt ở bước hiện tại, bạn có thể nhấn nốt của bước sau trước khi nhả phím cũ. Với nốt cần đánh lại, hãy nhả và nhấn lại phím đó. Điểm nhịp vẫn so với tốc độ bạn chọn.
- **Tăng dần** bật lặp từ đầu đoạn. Nếu tốc độ đang từ 100% trở lên, Mây bắt đầu ở 65%. Chơi hết vòng đúng ngay lần đầu và đạt ít nhất 90% nhịp để tăng 5 điểm phần trăm, tối đa 100%. Một bước đơn chỉ xét nốt. Tắt lặp để dừng tăng tốc.
- **Kết quả và ô hay sai** liệt kê tối đa 5 ô có từ hai lần sai nốt hoặc lệch nhịp, riêng cho từng chế độ tay. Chọn **Tập lặp** để tập riêng ô đó. Dùng **Cả bài** để mở lại toàn bài.
- **Tập tiếp** mở lại bài gần nhất. Chọn lại một bản phối trong thư viện để tập tiếp ở ô có dấu trang. Mây lưu riêng vị trí, đoạn A–B, tay, tốc độ, lặp, tăng dần, chế độ đệm, âm lượng đệm và ô hay sai cho từng bản trên máy. Nếu đã tập hết, lần sau bắt đầu ở đầu đoạn. Mở lại đúng tệp MIDI hoặc bản thu để khôi phục tiến độ. Dữ liệu không đồng bộ giữa các thiết bị.
- **Nghe đoạn** phát mẫu từ đầu đoạn. Khi dừng hoặc nghe hết, Mây trở về vị trí trước khi nghe và giữ kết quả lượt tập.

## Luyện tập và bản thu

- Nhấn biểu tượng đồng hồ trong màn hình chơi tự do để mở lại hoặc xóa từng bản thu tự lưu. Dữ liệu nằm trong Application Support của ứng dụng trên máy. Nên xuất tệp MIDI riêng trước khi gỡ ứng dụng.
- Chọn **Toàn bản** trên Mac, iPad, iPhone hoặc Android để xem [trường độ, dấu lặng và vạch nhịp](Mobile/README.md#hiệu-chỉnh-đàn-và-tập-theo-khuông). Khi nhập bằng Audiveris, các ô nhịp và số chỉ nhịp được lưu cùng bản nhạc. Các bản nhận dạng đã lưu từ phiên bản cũ có thể thiếu thông tin này. Chọn biểu tượng biểu đồ để xem điểm nốt và nhịp theo từng tay. Xem [cách hiệu chỉnh và tính điểm](Mobile/README.md#hiệu-chỉnh-đàn-và-tập-theo-khuông).
- Dùng `bash Tests/MobileAudio/check.sh` trên Mac để đo mức thay đổi âm lượng theo lực đánh trong bộ trộn iOS. Phép thử sử dụng 30 cao độ gốc, 127 mức lực và 8.192 khung mẫu stereo đầu tiên của từng nốt.

## Kiểm thử trên Mac Apple Silicon

Sau khi build, chạy `bash test.sh --bundled` để kiểm tra cả thư viện MIDI trong ứng dụng. Dùng `bash test.sh` để kiểm tra trực tiếp từ mã nguồn. Các bài kiểm tra mặc định dùng dữ liệu mẫu trong Design và Songbook.

Nhận dạng nâng cao trên Mac dùng [Audiveris](https://github.com/Audiveris/audiveris) cài riêng. Để kiểm thử với `bash test.sh --audiveris`, đặt ứng dụng tại `Tools/Audiveris.app`. Bản thu cá nhân và công cụ ngoài không được lưu trong Git.

## Tài nguyên

- [Nguồn bài tập và phạm vi sử dụng](Songbook/README.md#nguồn-và-phạm-vi). Các đoạn trích dành cho luyện tập cá nhân. Hãy kiểm tra quyền sử dụng từng tác phẩm và bản phối trước khi phát hành video.
- [Mẫu tiếng Salamander Grand Piano V3](Mobile/Piano/Credits.txt) của Alexander Holm được dùng trên iOS theo [CC BY 3.0](Mobile/Piano/LICENSE.txt).
