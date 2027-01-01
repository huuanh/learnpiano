# Mây Piano 0.9.8 · iPhone và iPad

Đích tối thiểu là iOS 17 và iPadOS 17. Dự án dùng SwiftUI, UIKit, Core MIDI, AVAudioEngine và C++17. Thư viện và tiếng đàn chạy ngoại tuyến, không cần CocoaPods, Swift Package hay thư viện Logic. Đã dùng Xcode 27.2 để kiểm tra.

Thư mục Core chứa phần C++ dùng chung với Mac và Android. Xcode tự biên dịch hai tệp Midi.cpp và Practice.cpp cùng dự án.

## Chạy bằng Xcode

1. Nếu tải bản ZIP, hãy giải nén toàn bộ. Giữ MayPiano.xcodeproj, Signing.xcconfig, Core, Sources, Mobile, Songbook và PianoThayMinh trong cùng thư mục. Mở **MayPiano.xcodeproj**.
2. Chọn scheme **MayPiano** rồi chọn một iPhone hoặc iPad Simulator. Nhấn **⌘R**.
3. Trên máy thật, đăng nhập tài khoản Apple trong Xcode, chọn target **MayPiano → Signing & Capabilities → Team**. Giữ Automatically manage signing. Nếu cần, thay **Bundle Identifier** mặc định bằng mã riêng duy nhất. Chọn thiết bị đã kết nối, bật Developer Mode khi thiết bị yêu cầu rồi nhấn **⌘R**. Xem [chạy trên thiết bị](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) và [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).

Để giữ cấu hình ký riêng trên máy, bạn có thể tạo `Signing.local.xcconfig` cạnh `Signing.xcconfig` và thêm dòng `DEVELOPMENT_TEAM = YOUR_TEAM_ID` với mã Team của bạn. Git và gói ZIP bỏ qua file này.

## Luyện từng tay

Mở **…** khi đang tập. Thử **Cát bụi**, chọn **Tập từng đoạn → Lượt 2 · Khổ 1** rồi chọn **Tự đệm → Tôi chơi phải · Mây đệm trái**.

- **Tự đệm** chơi phần còn lại sau khi bạn bấm đủ các nốt của bước hiện tại. Mây dùng tốc độ bạn chọn cho bước đầu, sau đó ước lượng nhịp từ các lần nhấn đúng và trường độ trong bản nhạc. Khi bạn chơi chậm, các nốt đệm giãn ra. Khi chơi quá nhanh, Mây ưu tiên nốt đầu, bass và hợp âm, có thể lược nốt rải. Mây chờ ở bước tiếp theo khi bạn ngừng chơi. Sau khoảng nghỉ dài, Mây lấy lại tốc độ đã chọn. Nếu bạn đổi tốc độ đột ngột, cụm đầu có thể hụt nốt cuối. Nếu phần đệm vào trước, bạn có thể chọn **Nghe đệm lấy đà**. Chỉ nốt của bạn được tính điểm. Tính năng cần bật tiếng và đoạn tập có nốt của cả hai tay.
- **Âm lượng đệm** cho phép đổi riêng lực phát nốt đệm từ 0 đến 100%, mặc định 75%. Chọn 0% để tắt tiếng đệm. Mức mới áp dụng từ nốt tiếp theo. Khi lặp A–B liên tục, phần đệm giữ nhịp đã đo từ vòng trước. Khoảng nghỉ dài đưa nhịp về tốc độ đã chọn.
- **Nối ngón** hoạt động tự động. Sau khi bấm đủ nốt ở bước hiện tại, bạn có thể nhấn nốt của bước sau trước khi nhả phím cũ. Với nốt cần đánh lại, hãy nhả và nhấn lại phím đó. Điểm nhịp vẫn so với tốc độ bạn chọn.
- **Tăng dần** bật lặp từ đầu đoạn. Nếu tốc độ đang từ 100% trở lên, Mây bắt đầu ở 65%. Chơi hết vòng đúng ngay lần đầu và đạt ít nhất 90% nhịp để tăng 5 điểm phần trăm, tối đa 100%. Một bước đơn chỉ xét nốt. Tắt lặp để dừng tăng tốc.
- **Kết quả và ô hay sai** liệt kê tối đa 5 ô có từ hai lần sai nốt hoặc lệch nhịp, riêng cho từng chế độ tay. Chọn **Tập lặp** để tập riêng ô đó. Dùng **Cả bài** để mở lại toàn bài.
- **Tập tiếp** mở lại bài gần nhất. Chọn lại một bản phối trong thư viện để tập tiếp ở ô có dấu trang. Mây lưu riêng vị trí, đoạn A–B, tay, tốc độ, lặp, tăng dần, chế độ đệm, âm lượng đệm và ô hay sai cho từng bản trên máy. Nếu đã tập hết, lần sau bắt đầu ở đầu đoạn. Mở lại đúng tệp MIDI hoặc bản thu để khôi phục tiến độ. Dữ liệu không đồng bộ giữa các thiết bị.
- Chạm **▶** để nghe từ bước đang chọn, **⏸** để tạm dừng. Thanh tua và ô BPM có ở cả màn hình tập và **Toàn bản**. Khi chuyển qua lại, bài tiếp tục phát hoặc giữ nguyên vị trí tạm dừng. Khi dừng hoặc nghe hết, Mây trở về vị trí trước khi nghe và giữ kết quả lượt tập.

## Chơi và học

- Nhấn nhiều phím hoặc vuốt trên bàn phím. Vị trí chạm gần cuối phím cho tiếng mạnh hơn. Dùng dấu – và + để đổi quãng tám. Xoay ngang để có thêm phím. Vào nút thanh trượt để đặt số quãng tám, lực phím, âm lượng, độ vang và sắc âm.
- Kết nối đàn tương thích USB MIDI bằng cáp dữ liệu và đầu chuyển phù hợp. Mở **Âm thanh và MIDI** để chọn cổng. Nếu đàn lấy điện qua USB và thiết bị không đủ nguồn, dùng hub có cấp nguồn. Khi nhận dạng LX706, Mây ban đầu tắt tiếng nội bộ để tránh đánh trùng với tiếng đàn. Có thể bật lại trong cài đặt.
- Chọn **Học đàn → Bản nhạc → Thể loại → Nhạc Trịnh** để xem 5 ca khúc, mỗi bài có đủ 5 mức từ dễ tới khó. Chọn tên bài trong **Ca khúc**, rồi chọn cấp độ. Trong khi tập, mở **… → Tập từng đoạn** để chọn một phần hoặc trở lại **Cả bài**. Khi chơi, mũi tên chỉ hợp âm của ô kế tiếp nếu có thay đổi. Mở **Toàn bản** để xem hợp âm phía trên từng ô.
- **Học đàn → Piano thầy Minh** có 69 bài tập theo thứ tự trong sách. Chạm tên bài để tập hoặc nghe thử, hoặc chạm biểu tượng tài liệu để xem bản in. Hai đề thi nằm riêng ở cuối danh sách.
- **Học đàn** có 91 bài tập, 8 bài luyện ngón và bộ lọc 61 phím. Tìm tên không dấu, ví dụ “thang cuoi”. Tập theo phím sáng, tay trái màu cam và tay phải màu xanh. Bấm đủ nốt rồi nối sang bước sau hoặc nhả phím. Mở menu … để đánh dấu đoạn A–B, chỉnh ngón hoặc xuất MP4.
- **Thu** ghi sự kiện MIDI. Dùng menu … sau khi dừng để tập lại hoặc lưu MIDI vào Tệp. Mây tự lưu riêng từng bản trên máy, ngay từ nốt đầu, sau đó khoảng một giây một lần khi có thay đổi và khi dừng. Sau khi mở lại ứng dụng, bản gần nhất có thể phát ngay. Nhấn biểu tượng đồng hồ ở màn hình chơi tự do để mở hoặc xóa bản cũ. Nếu ứng dụng bị đóng đột ngột, phần cuối sau lần ghi gần nhất có thể bị mất. Hãy xuất MIDI vào Tệp để giữ bản sao trước khi gỡ ứng dụng.
- **Ảnh & PDF** nhập từ ứng dụng Tệp, có thể chọn nhiều trang nhạc. Đọc nhanh ước lượng cao độ từ khuông in thẳng, mỗi nhóm cách nhau một phách. Cần kiểm tra nốt và tiết tấu. Audiveris chỉ tích hợp trong bản Mac.
- Khi xuất MP4, giữ ứng dụng mở và dùng Chia sẻ để lưu video. Bản iOS dùng bộ tiếng Salamander thay cho Steinway của Mac. Các bản tập và gợi ý ngón dùng cho học cá nhân. Xem nguồn tác phẩm trong Songbook/README.md trước khi chia sẻ nội dung.

## Hiệu chỉnh đàn và tập theo khuông

1. Kết nối GX61, mở **Âm thanh và MIDI → Hiệu chỉnh lực phím → Đo 15 lần nhấn**. Chơi cùng một phím, 5 lần nhẹ, 5 lần vừa rồi 5 lần mạnh. Mây kiểm tra các mức lực và tự lưu theo tên cổng. Nếu ba mức quá gần nhau, hãy kiểm tra chế độ lực phím cố định trên đàn rồi đo lại.
2. Trong **Học đàn**, khuông trên dùng khóa Sol cho tay phải, khuông dưới dùng khóa Fa cho tay trái. Cột sáng chạy theo bước khi nghe hoặc tự tập. Chạm **Toàn bản** cạnh tên bài để xem toàn bản, cuộn và phóng to. Khi dừng phát, chạm một nốt trong đoạn A–B để bắt đầu lượt mới ở bước tương ứng. Dùng **Thẻ nốt** hoặc **Khuông** để đổi cách xem. Khi tập riêng một tay, cả hai khuông vẫn hiện để đọc phần đệm.
3. Chọn tốc độ trước khi tập, chơi đủ nốt rồi nối ngón hoặc nhả phím để qua bước. Mở **… → Kết quả từng tay**. Điểm nốt bằng số nốt đúng ở lần thử đầu chia cho số nốt cần chơi cộng số nốt thừa. Tay được tính theo bản tập. Nốt thừa được gán cho tay có cao độ gần nhất trong bước.
4. Điểm nhịp so thời gian nhấn với bước trước theo tốc độ đã chọn, cho phép lệch 20% khoảng cách giữa hai bước, tối thiểu 60 ms và tối đa 180 ms. Nốt thiếu ở bước có chấm nhịp cũng làm giảm điểm. Bước đầu, bước sau khi tạm dừng hay đổi tốc độ chỉ lấy mốc. Khi bắt đầu lại, đổi tay, tua hoặc nghe mẫu, điểm được tính lại. Khi lặp A–B, kết quả vòng trước còn hiện đến khi chấm bước đầu của vòng mới.

## Đọc bản nhạc

- Nốt tròn, trắng, đen, móc đơn, móc kép và các giá trị ngắn hơn có hình nốt, thân và đuôi tương ứng. Dấu chấm kéo dài trường độ. Các nốt ngắn cùng nhóm phách có thể dùng chung thanh nối. Cung nối giữ một nốt qua hai giá trị hoặc qua vạch nhịp.
- Hai tay dùng chung vạch nhịp. Dấu lặng trọn ô nằm giữa ô, kể cả ô 3/4. Với bản có lấy đà, ô đầu ngắn hơn và ô đầy đủ kế tiếp mang số 1. Dấu hóa được ghi cạnh nốt thay vì nhóm ở đầu dòng.
- Thử **Thằng Cuội · Đệm rải** để xem lấy đà và móc kép. **Always With Me** có ba ô tay phải nghỉ ở đầu. Đổi tốc độ tập không đổi hình nốt.
- MIDI dùng phách và số chỉ nhịp trong tệp. Bản ghi trực tiếp dùng lưới 120 BPM và nhịp 4/4 để ước lượng. Khi tệp thiếu số chỉ nhịp, Mây mặc định 4/4. Đọc nhanh ảnh trên iPad vẫn ước lượng mỗi nhóm nốt một phách. Khuông được dựng từ dữ liệu đã nhận dạng, nên cần soát lại lấy đà, nốt luyến, liên ba và bè chồng phức tạp với bản gốc.

## Nguồn âm thanh

[Salamander Grand Piano V3](https://github.com/sfzinstruments/SalamanderGrandPiano) của Alexander Holm, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Ứng dụng hòa hai lớp lực liền kề và cân bằng năng lượng phần đầu mỗi nốt. 90 tệp MP3 của [Tone Piano](https://github.com/tambien/Piano/tree/0cd2c034f820c53e83ab22f5c13bd490b9e4de85/audio) gồm 30 cao độ và ba lớp lực. Khi phát, Mây cắt khoảng lặng, giới hạn mẫu ở 10 giây, làm nhỏ dần đuôi âm và nội suy cao độ. Xem Mobile/Piano/Credits.txt và LICENSE.txt.

## Kiểm thử

Chạy Debug trên Simulator với đối số --check-mobile để kiểm tra hiệu chỉnh mô phỏng, chấm điểm, tự lưu, MIDI, hai tay, 91 bài và một video dọc ngắn. Kết quả nằm trong thư mục Documents của ứng dụng mô phỏng, gồm checks.txt, check.mid và check.mp4. Chế độ này chỉ được biên dịch trong Debug Simulator. Tốc độ phản hồi, cáp và âm thanh cần được thử trên thiết bị đích.
