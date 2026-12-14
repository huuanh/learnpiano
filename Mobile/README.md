# Mây Piano 0.8.0 · iPhone và iPad

Đích tối thiểu là iOS 17 và iPadOS 17. Dự án dùng SwiftUI, UIKit, Core MIDI, AVAudioEngine và C++17. Thư viện và tiếng đàn chạy ngoại tuyến, không cần CocoaPods, Swift Package hay thư viện Logic. Đã dùng Xcode 27.2 để kiểm tra.

## Chạy bằng Xcode

1. Nếu tải bản ZIP, hãy giải nén toàn bộ. Giữ MayPiano.xcodeproj, Sources, Mobile và Songbook trong cùng thư mục. Mở **MayPiano.xcodeproj**.
2. Chọn scheme **MayPiano** rồi chọn một iPhone hoặc iPad Simulator. Nhấn **⌘R**.
3. Trên máy thật, đăng nhập tài khoản Apple trong Xcode, chọn target **MayPiano → Signing & Capabilities → Team**. Giữ Automatically manage signing. Nếu cần, thay **Bundle Identifier** mặc định bằng mã riêng duy nhất. Chọn thiết bị đã kết nối, bật Developer Mode khi thiết bị yêu cầu rồi nhấn **⌘R**. Xem [chạy trên thiết bị](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) và [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).

Đây là dự án mã nguồn. Không có tài khoản, chứng chỉ hoặc hồ sơ ký cá nhân trong gói.

## Chơi và học

- Nhấn nhiều phím hoặc vuốt trên bàn phím. Vị trí chạm gần cuối phím cho tiếng mạnh hơn. Dùng dấu – và + để đổi quãng tám. Xoay ngang để có thêm phím. Vào nút thanh trượt để đặt số quãng tám, lực phím, âm lượng, độ vang và sắc âm.
- Kết nối đàn tương thích USB MIDI bằng cáp dữ liệu và đầu chuyển phù hợp. Mở **Âm thanh và MIDI** để chọn cổng. Nếu đàn lấy điện qua USB và thiết bị không đủ nguồn, dùng hub có cấp nguồn. Khi nhận dạng LX706, Mây ban đầu tắt tiếng nội bộ để tránh đánh trùng với tiếng đàn. Có thể bật lại trong cài đặt.
- **Học đàn** có 56 bài tập, 7 bài luyện ngón và bộ lọc 61 phím. Tìm tên không dấu, ví dụ “thang cuoi”. Tập theo phím sáng, tay trái màu cam và tay phải màu xanh. Bấm đủ nốt rồi nhả phím để qua bước. Mở menu … để đánh dấu đoạn A–B, chỉnh ngón hoặc xuất MP4.
- **Thu** ghi sự kiện MIDI. Dùng menu … sau khi dừng để tập lại hoặc lưu MIDI vào Tệp. Bản thu chưa lưu chỉ ở trong phiên hiện tại. Trong Học đàn chọn **Mở MIDI** để đọc lại.
- **Ảnh & PDF** nhập từ ứng dụng Tệp, có thể chọn nhiều trang nhạc. Đọc nhanh ước lượng cao độ từ khuông in thẳng, mỗi nhóm cách nhau một phách. Cần kiểm tra nốt và tiết tấu. Audiveris chỉ tích hợp trong bản Mac.
- Khi xuất MP4, giữ ứng dụng mở và dùng Chia sẻ để lưu video. Bản iOS dùng bộ tiếng Salamander thay cho Steinway của Mac. Các bản tập và gợi ý ngón dùng cho học cá nhân. Xem nguồn tác phẩm trong Songbook/README.md trước khi chia sẻ nội dung.

## Nguồn âm thanh

[Salamander Grand Piano V3](https://github.com/sfzinstruments/SalamanderGrandPiano) của Alexander Holm, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). 90 tệp MP3 của [Tone Piano](https://github.com/tambien/Piano/tree/0cd2c034f820c53e83ab22f5c13bd490b9e4de85/audio) gồm 30 cao độ và ba lớp lực. Khi phát, Mây cắt khoảng lặng, giới hạn mẫu ở 10 giây, làm nhỏ dần đuôi âm và nội suy cao độ. Xem Mobile/Piano/Credits.txt và LICENSE.txt.

## Kiểm thử

Chạy Debug trên Simulator với đối số --check-mobile để kiểm tra MIDI, hai tay, 56 bài và một video dọc ngắn. Kết quả nằm trong thư mục Documents của ứng dụng mô phỏng, gồm checks.txt, check.mid và check.mp4. Chế độ này chỉ được biên dịch trong Debug Simulator. Tốc độ phản hồi, cáp và âm thanh cần được thử trên thiết bị đích.
