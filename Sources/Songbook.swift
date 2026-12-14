import Foundation

enum SongGenre:String,CaseIterable {
    case viet="Nhạc Việt",world="Quốc tế",cinema="Phim & piano",classical="Cổ điển"
}

struct StudySong:Identifiable {
    let id:String
    let level:Int
    let genre:SongGenre
    let title:String
    let artist:String
    let edition:String
    let tip:String
    let fits61:Bool
    let aliases:String

    init(_ id:String,_ level:Int,_ genre:SongGenre,_ title:String,_ artist:String,_ edition:String,
         _ tip:String,wide:Bool=false,aliases:String="") {
        self.id=id; self.level=level; self.genre=genre; self.title=title
        self.artist=artist; self.edition=edition; self.tip=tip
        self.fits61 = !wide; self.aliases=aliases
    }
    func matches(_ query:String)->Bool {
        func words(_ string:String)->[Substring] {
            let text=string.lowercased().folding(options:.diacriticInsensitive,locale:Locale(identifier:"en_US_POSIX"))
                .replacingOccurrences(of:"đ",with:"d")
            return text.split{!$0.isLetter && !$0.isNumber}
        }
        let index=words([title,artist,genre.rawValue,edition,aliases].joined(separator:" ")).joined(separator:" ")
        return words(query).allSatisfy{index.contains(String($0))}
    }
    func load(in folder:URL?=Bundle.main.resourceURL?.appending(path:"Songbook")) throws->Piece {
        guard let folder else { throw StudyError.unsupported }
        let raw=try Piece.load(folder.appending(path:id+".mid"),trebleFirst:id != "prelude")
        return Piece(title:title,tip:tip,notes:raw.notes,pedals:raw.pedals,analysisKey:raw.analysisKey)
    }

    static let levels=["Mới bắt đầu","Dễ","Trung bình","Khá","Nâng cao"]
    static let all:[StudySong]=[
        .init("chiec-den-ong-sao",1,.viet,"Chiếc đèn ông sao","Phạm Tuyên","Bản dễ","Giữ tay trái trọn ô. Tập đều bốn nốt Đô – Rê – Mi – Rê bằng tay phải.",aliases:"Trung thu thiếu nhi"),
        .init("ca-nha-thuong-nhau",1,.viet,"Cả nhà thương nhau","Phan Văn Minh","Bản dễ","Tay phải bắt đầu ở Đô5. Giữ tay trái trọn ô, nghe màu hợp âm thay đổi khi lặp lại.",aliases:"thiếu nhi gia đình"),
        .init("bac-kim-thang",1,.viet,"Bắc kim thang","Dân ca Nam Bộ","Bản dễ","Tập chậm ba nốt Mi – Rê – Đô. Đặt sẵn ngón cái ở Sol4 trước khi đổi câu.",aliases:"đồng dao thiếu nhi"),
        .init("ly-cay-bong",1,.viet,"Lý cây bông","Dân ca Nam Bộ","Chủ đề giản lược","Chia nhỏ các cặp Rê – Đô. Tập riêng câu sau từ Sol4 trước khi ghép tay trái.",aliases:"lí cây bông"),
        .init("mary",1,.world,"Mary Had a Little Lamb","Dân ca Mỹ","Bản dễ","Tay phải bắt đầu ở Mi4. Tay trái chỉ đổi nốt ở đầu ô."),
        .init("butterfly",1,.viet,"Kìa con bướm vàng","Giai điệu Pháp","Bản dễ","Chơi từng cặp câu giống nhau. Giữ đều nốt Đô3 bên trái.",aliases:"Frère Jacques"),
        .init("twinkle",1,.world,"Twinkle, Twinkle, Little Star","Giai điệu Pháp","Bản dễ","Tập riêng quãng Đô – Sol, sau đó thêm nốt trầm.",aliases:"Ngôi sao nhỏ"),
        .init("ode",1,.classical,"Ode to Joy","L. van Beethoven","Chủ đề","Giữ tay phải trên năm phím Đô đến Sol. Nhấn nhẹ đầu câu.",aliases:"Khúc ca hoan lạc Giao hưởng số 9"),
        .init("inh-la-oi",1,.viet,"Inh lả ơi","Dân ca Thái","Bản dễ","Đếm hai phách mỗi ô. Tách rõ hai nốt ngắn ở cuối câu."),
        .init("birthday",1,.world,"Happy Birthday","Giai điệu sinh nhật","Bản dễ","Bắt đầu bằng hai nốt Sol lấy đà. Chuẩn bị cú nhảy lên Sol5.",aliases:"Chúc mừng sinh nhật"),
        .init("thang-cuoi",2,.viet,"Thằng Cuội","Lê Thương","Bản dễ · Fa trưởng","Lấy đà Fa5 – Rê5. Giữ Đô5 ba móc đơn rồi nhấn nhẹ nốt Rê5 ngắn.",aliases:"chú Cuội bóng trăng trắng ngà Trung thu Tôi thấy hoa vàng trên cỏ xanh"),
        .init("beo-dat-may-troi",2,.viet,"Bèo dạt mây trôi","Dân ca Bắc Bộ","Bản dễ · Đô trưởng","Lấy đà bằng Đô5. Đếm hai phách mỗi ô và giữ tay trái khi tay phải luyến.",aliases:"quan họ Bắc Ninh dân ca trữ tình"),
        .init("di-cay",2,.viet,"Đi cấy","Dân ca Thanh Hóa","Chủ đề giản lược","Nhả tay sau mỗi câu. Luyện riêng hai lần nhảy Đô5 – Sol4 ở đầu bài.",aliases:"lên chùa bẻ một cành sen"),
        .init("bui-phan",2,.viet,"Bụi phấn","Vũ Hoàng · Lê Văn Lộc","Trích đoạn giản lược","Tìm phím Si giáng trước khi chơi. Tay trái đổi nốt vào phách 1 và 3.",aliases:"thầy cô ngày nhà giáo"),
        .init("sau-tat-ca",2,.viet,"Sau tất cả","ERIK · Khắc Hưng","Đoạn đầu","Giữ nốt Sol cuối câu đầu đủ hai phách. Tách chậm các cặp nốt móc đơn.",aliases:"ST 319 ballad"),
        .init("trong-com",2,.viet,"Trống cơm","Dân ca Bắc Bộ","Chủ đề giản lược","Đặt ngón cái ở Fa4. Tập riêng vòng Sol – Fa – Sol rồi thêm hai nốt trầm mỗi ô.",aliases:"quan họ"),
        .init("bells",2,.world,"Jingle Bells","James L. Pierpont","Điệp khúc","Giữ các nốt Mi lặp lại đều nhau rồi thêm phần đệm.",aliases:"Giáng sinh"),
        .init("silent",2,.world,"Silent Night","Franz X. Gruber","Bản dễ","Đếm 1–2–3, 4–5–6. Để giai điệu nổi trên hai nhịp đệm.",aliases:"Đêm thánh vô cùng Noel"),
        .init("love",2,.world,"Can’t Help Falling in Love","Elvis Presley","Đoạn đầu","Đếm nhịp 6/8 theo hai nhóm ba. Giữ nốt dài thật mềm."),
        .init("auld",2,.world,"Auld Lang Syne","Dân ca Scotland","Bản dễ","Lấy đà bằng Sol3. Chú ý các cặp nốt dài – ngắn.",aliases:"Tạm biệt"),
        .init("mot-nha",2,.viet,"Một nhà","Da LAB","Đệm hợp âm","Chơi C – G – Am – F. Giữ nốt chung khi đổi thế đảo."),
        .init("nang-tho",2,.viet,"Nàng thơ","Hoàng Dũng","Điệp khúc giản lược","Nghe từng câu rồi tập tay phải. Tay trái đổi nốt mỗi hai phách."),
        .init("laputa",2,.cinema,"Castle in the Sky","Joe Hisaishi · Laputa","Chủ đề giản lược","Chơi chậm hai nốt lấy đà Mi – Fa thăng. Nối các câu tay phải.",aliases:"Ghibli anime Kimi wo Nosete Lâu đài trên không"),
        .init("ly-cay-da",3,.viet,"Lý cây đa","Dân ca quan họ Bắc Ninh","Chủ đề giản lược","Giữ bốn phách đều tay trái. Nối nhẹ các cặp Rê – Đô ở cuối câu.",aliases:"lí cây đa trẩy hội"),
        .init("co-la",3,.viet,"Cò lả","Dân ca Bắc Bộ","Chủ đề giản lược","Tập riêng cụm Sol – Đô5 – La – Sol. Giữ nhẹ phần đệm khi ghép hai tay.",aliases:"con cò bay lả bay la"),
        .init("em-gai-mua",3,.viet,"Em gái mưa","Hương Tràm · Mr. Siro","Trích đoạn giản lược","Tập chậm cú nhảy Mi – Đô5. Chú ý Sol thăng ở ô 8 trước khi tay trái chuyển sang rải.",aliases:"ballad"),
        .init("hon-ca-yeu",3,.viet,"Hơn cả yêu","Đức Phúc · Khắc Hưng","Điệp khúc giản lược","Tập tay trái riêng ở ô 6–8. Tay phải giữ Rê trong khi tay trái rải phía dưới.",aliases:"ballad"),
        .init("bong-bong-bang-bang",3,.viet,"Bống bống bang bang","365 · Only C","Trích đoạn giản lược","Ở ô 9, đổi luân phiên ngón 3 và 2 cho chuỗi Sol5 lặp lại. Giữ nhịp đệm đều.",aliases:"365daband Tấm Cám chuyện chưa kể"),
        .init("cat-doi-noi-sau",3,.viet,"Cắt đôi nỗi sầu","Tăng Duy Tân","Đoạn đầu","Đếm thành tám nhịp nhỏ mỗi ô. Từ ô 9, nhả hợp âm trái trước khi trở về nốt trầm.",aliases:"dance"),
        .init("chang-trai",3,.viet,"Có chàng trai viết lên cây","Phan Mạnh Quỳnh","Đệm rải","Giữ đều C – Em – Am – F khi tay phải chuyển sang móc đơn.",aliases:"Mắt biếc"),
        .init("noi-nay",3,.viet,"Nơi này có anh","Sơn Tùng M-TP","Điệp khúc giản lược","Lặp riêng câu Mi – Fa – Sol. Tăng tốc sau khi tay trái vào đúng phách."),
        .init("let-it-be",3,.world,"Let It Be","The Beatles","Đệm hợp âm","Tập đổi hợp âm gọn. Chú ý đường bass Fa – Mi – Rê – Đô."),
        .init("titanic",3,.cinema,"My Heart Will Go On","Céline Dion · Titanic","Điệp khúc giản lược","Tập riêng nhịp rải tay trái. Đưa giai điệu tay phải lên trên.",aliases:"James Horner"),
        .init("elise-theme",3,.classical,"Für Elise · Chủ đề","L. van Beethoven","Bản 61 phím","Đổi nhẹ Mi – Rê thăng. Ghép phần rải tay trái ở đầu ô.",aliases:"Thư gửi Elise"),
        .init("interstellar",3,.cinema,"Interstellar","Hans Zimmer","Đệm 6/8","Giữ nốt Mi trên đều đặn. Đổi bass sau mỗi hai nhóm ba nốt.",aliases:"Hố đen tử thần"),
        .init("someone",3,.world,"Someone Like You","Adele","Đệm rải","Thả lỏng cổ tay khi lặp mẫu bốn nốt trên nền bass đi xuống."),
        .init("minuet",3,.classical,"Minuet in G","Christian Petzold · BWV Anh. 114","Bản nhạc","Nhấn nhẹ phách đầu. Tập riêng từng câu bốn ô nhịp.",aliases:"Bach Menuet Sol trưởng"),
        .init("thang-cuoi-rai",4,.viet,"Thằng Cuội · Đệm rải","Lê Thương","Biến tấu · Fa trưởng","Tập riêng đệm móc đơn. Lượt hai giữ nốt đôi tay phải trên nền rải chậm.",aliases:"chú Cuội bóng trăng trắng ngà Trung thu Tôi thấy hoa vàng trên cỏ xanh"),
        .init("beo-dat-may-troi-luyen",4,.viet,"Bèo dạt mây trôi · Nốt luyến","Dân ca Bắc Bộ","Bản luyến · La trưởng","Bắt đầu ở 50%. Chạm nhẹ nốt hoa mỹ, giữ mạch hai phách bằng tay trái.",aliases:"quan họ Bắc Ninh dân ca trữ tình hoa mỹ"),
        .init("chac-ai-do-se-ve",4,.viet,"Chắc ai đó sẽ về","Sơn Tùng M-TP","Đoạn đầu","Từ ô 9, giữ nốt đôi tay phải trong khi tay trái đổi sang rải móc đơn.",aliases:"Chàng trai năm ấy MTP ballad"),
        .init("tai-sinh",4,.viet,"Tái sinh","Tùng Dương · Tăng Duy Tân","Trích đoạn giản lược","Đánh dấu Si giáng, Mi giáng. Tập chuyển từ rải đều sang nhảy bass ở ô 17.",aliases:"Drum7"),
        .init("bac-bling",4,.viet,"Bắc Bling","Hòa Minzy · Masew","Trích đoạn giản lược","Tập ô 4 và 8 ở 50% để tách cặp móc kép. Sang ô 9 giữ tay trái rải nhẹ.",aliases:"Bắc Ninh Xuân Hinh Tuấn Cry"),
        .init("canon",4,.classical,"Canon in D","Johann Pachelbel","Chủ đề & biến tấu","Thuộc tám nốt trầm trước khi ghép phần biến tấu.",aliases:"Canon Rê trưởng"),
        .init("river",4,.cinema,"River Flows in You","Yiruma","Đệm rải","Tập riêng mẫu rải F♯m – Dsus2 – A – E rồi ghép hai tay."),
        .init("always",4,.cinema,"Always With Me","Spirited Away · Thầy Cường","Bản 38 ô nhịp","Đếm ba phách. Từ ô 22, giữ tay trái nhẹ khi chuyển sang hợp âm.",aliases:"Ghibli anime Vùng đất linh hồn Itsumo Nando Demo Youmi Kimura"),
        .init("gymnopedie",4,.classical,"Gymnopédie No. 1","Erik Satie","Bản nhạc","Định vị hợp âm trước khi tay trái nhảy từ nốt trầm lên.",wide:true),
        .init("prelude",4,.classical,"Prelude in C","J. S. Bach · BWV 846","Bản nhạc","Giữ nốt trầm và chơi đều từng nhóm bốn móc kép.",aliases:"Prelude Đô trưởng"),
        .init("arabesque",4,.classical,"L’Arabesque","F. Burgmüller · Op. 100 số 2","Bản nhạc","Bắt đầu ở 50%. Tập những cụm năm nốt thật đều rồi đổi tay."),
        .init("mot-vong-viet-nam",5,.viet,"Một vòng Việt Nam","Tùng Dương · Đông Thiên Đức","Chủ đề & biến tấu","Tách câu nốt đôi ở ô 15–16. Từ ô 17, tập riêng tay trái theo nhóm bốn móc kép.",aliases:"quê hương"),
        .init("see-tinh",5,.viet,"See Tình","Hoàng Thùy Linh · DTAP","Điệp khúc & biến tấu","Giữ nhịp đảo phách tay trái. Từ ô 17, tập chậm bốn nốt Sol – Fa – Rê – Đô cuối câu.",aliases:"dance"),
        .init("lac-troi",5,.viet,"Lạc trôi","Sơn Tùng M-TP","Chủ đề & biến tấu","Tập cụm luyến ở ô 5–6 trước. Từ ô 17, ghép nốt đôi với từng nhóm móc kép tay trái.",aliases:"MTP"),
        .init("elise",5,.classical,"Für Elise","L. van Beethoven · WoO 59","Bản nhạc","Đánh dấu A–B ở đoạn giữa. Giảm tốc trước khi tập chuỗi nốt nhanh.",wide:true,aliases:"Thư gửi Elise"),
        .init("chopin",5,.classical,"Prelude in E minor","F. Chopin · Op. 28 số 4","Bản nhạc","Giảm lực các hợp âm tay trái để giữ giai điệu liền tiếng.",wide:true,aliases:"Mi thứ"),
        .init("turca",5,.classical,"Rondo Alla Turca","W. A. Mozart · K. 331","Bản nhạc","Tập ở 50%. Chia nhỏ đoạn quãng tám và các cụm hoa mỹ.",aliases:"Turkish March Hành khúc Thổ Nhĩ Kỳ"),
        .init("clair-de-lune",5,.classical,"Clair de lune","Claude Debussy","Bản nhạc","Tập riêng từng bè rồi ghép ở tốc độ chậm. Giữ nét giai điệu trên.",wide:true,aliases:"Ánh trăng"),
        .init("entertainer",5,.classical,"The Entertainer","Scott Joplin","Bản nhạc","Ổn định nhịp nhảy tay trái trước khi thêm giai điệu đảo phách.",wide:true,aliases:"ragtime")
    ]
}
