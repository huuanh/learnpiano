# Lõi Mây Piano

Chỉ dùng thư viện chuẩn C++17. Mọi mốc thời gian trong giao diện C đều tính bằng giây. Số phím MIDI từ 0 đến 127, vùng phân tích bài piano từ 21 đến 108. Mỗi phiên tập do một luồng điều khiển quản lý.

- `Midi.cpp` chuẩn hóa thông điệp MIDI 1.0, ghép nhấn và nhả phím, phân cụm theo độ trùng thời gian, tìm cách phân tay và chọn ngón bằng quy hoạch động. Thứ tự nốt đầu vào là thời gian tăng dần. Kết quả vẫn theo thứ tự đó để giữ nguyên số thứ tự của các chỉnh sửa. Số ngón 0 có nghĩa là ẩn.
- `Practice.cpp` quyết định nhận hợp âm, nối ngón, nốt thừa và lúc kết thúc bước. Lần thử đầu tính điểm. Lần sửa đúng có thể làm mốc nhịp cho bước kế tiếp. Điểm nhịp theo tốc độ đặt, nhịp đệm theo thời điểm nhấn phím thực tế.
- `mpCue` nhận nốt từ bước hiện tại đến ngay trước bước tiếp theo. `mpTick` phát lệnh theo đồng hồ đơn điệu của thiết bị. Đọc kết quả trước lần tick kế tiếp. Khi đổi bài hoặc dừng, ứng dụng gửi lệnh tắt tiếng và giải phóng phiên đệm. Khi lặp liên tục, giữ ước lượng nhịp và xóa các nốt còn lại bằng `mpStopNotes`.
- Không gọi bộ phân tích hoặc JNI bên trong luồng kết xuất âm thanh. macOS và iOS gọi giao diện C qua Grand.h và Bridge.h. Android gọi qua PracticeJNI.cpp. Việc đọc tệp MIDI của Apple, kết nối USB, giao diện, giới hạn đoạn tập và bộ trộn âm thanh thuộc từng ứng dụng. Android dùng dữ liệu nốt xuất từ thư viện và tự tính lại tay, ngón khi mở bài.

## Kiểm tra

Từ thư mục gốc trên Mac, chạy `bash test.sh --midi` để kiểm tra bộ bài, MIDI ảo, tự đệm ở hai chế độ tay và chấm điểm. Có thể thêm `--gx61` khi có bản thu cục bộ Recordings/GX61-01.mid. Chạy `bash Android/build.sh` trước khi thử `Tests/AndroidCore/check.sh` với ANDROID_SERIAL của máy ảo Android. Gói Xcode được tạo bằng `bash Packaging/ios-project.sh`.

Các bản build tắt phép gộp nhân cộng dấu phẩy động cho hai tệp lõi để giữ kết quả so sánh chi phí nhất quán giữa kiến trúc CPU. Khi sửa thuật toán, xuất lại dữ liệu Android trước khi chạy đối chiếu.
