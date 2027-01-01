# VieTy

VieTy là bộ gõ tiếng Việt cho macOS, gõ được kiểu Telex và VNI, và để yên phần lớn từ tiếng Anh khi bạn gõ lẫn hai thứ tiếng.

Đây là bản 0.1.0, mới chạy thử trên một máy (macOS 27.3.1, Apple silicon). Phần lớn ứng dụng chưa được thử bằng tay, xem [bảng cần kiểm tra](#kiểm-tra-bằng-tay).

## VieTy làm được gì

- **Gõ lẫn tiếng Anh:** `Tieengs Vieetj test file windows` ra `Tiếng Việt test file windows`.
- **Không gạch chân ở nơi có thể:** ứng dụng nào báo đúng nội dung ô nhập thì VieTy sửa thẳng vào chữ. Nơi khác, từ đang gõ có gạch chân cho đến khi gõ xong.
- **Không sửa nhầm:** VieTy đọc lại chữ trước con trỏ rồi mới sửa. Nếu không khớp, VieTy để nguyên. Vì vậy đôi khi một từ bị thiếu dấu.
- **Không xin quyền nào:** không cần quyền Trợ năng hay Theo dõi đầu vào.
- **Riêng tư:** không dùng mạng, không ghi lại chữ bạn gõ. Ngoại lệ duy nhất là những từ bạn chủ động đổi bằng phím tắt “đổi lại từ”. Bạn xem và xoá chúng ở Cài đặt > Từ đã học.

## Build

Cần macOS 14 trở lên và Command Line Tools (`xcode-select --install`), không cần Xcode.

```sh
scripts/test.sh        # kiểm tra mã nguồn và chạy toàn bộ test
scripts/build-app.sh   # tạo và ký bản build trong dist/
```

Bản build nằm ở `dist/VieTy.bundle-staging`. Tên này cố ý không có đuôi `.app`: nếu có, macOS có thể chạy nhầm bản đó thay cho bản đã cài. Đừng đổi tên hay mở nó bằng tay.

Luôn build qua `scripts/swiftw` hoặc hai lệnh trên. Lệnh này chạy ở mức ưu tiên thấp để máy không bị lag.

## Cài lần đầu

```sh
scripts/install.sh
```

1. VieTy được chép vào `~/Library/Input Methods`. Không cần mật khẩu quản trị.
2. Nếu macOS hỏi có cho phép bật bộ gõ không, hãy đồng ý. Cảnh báo này hiện với mọi bộ gõ không phải của Apple.
3. Nếu chưa thấy VieTy, mở **Cài đặt hệ thống > Bàn phím > Nguồn nhập > Sửa > +**, rồi thêm VieTy trong nhóm Tiếng Việt. Nếu vẫn không thấy, hãy đăng xuất rồi đăng nhập lại.
4. Chọn VieTy ở biểu tượng bộ gõ trên thanh menu. Nên giữ lại một bộ gõ của Apple để dự phòng.
5. Tắt các bộ gõ tiếng Việt khác (OpenKey, EVKey, Unikey…), vì hai bộ gõ chạy cùng lúc làm chữ bị lặp hoặc sai dấu.

## Cập nhật

```sh
scripts/build-app.sh && scripts/install.sh
```

Cài đặt và các từ đã học được giữ nguyên. Bản cũ được cất ở `~/Library/Application Support/VieTy/Previous`. Nếu chép bản mới bị lỗi, bản cũ được trả lại.

Biểu tượng trên thanh menu có thể vẫn là hình cũ cho đến khi bạn đăng nhập lại.

Xem trạng thái bất cứ lúc nào:

```sh
~/Library/Input\ Methods/VieTy.app/Contents/MacOS/VieTy --status
```

## Phát hành

1. Trên `main`, tăng số trong file `VERSION`, ví dụ `0.1.0` thành `0.2.0`.
2. Merge `main` vào `release`.
3. GitHub Actions chạy test, build, rồi tạo tag `v0.2.0` và trang phát hành kèm file zip.

Nếu quên tăng `VERSION`, lượt kiểm tra sẽ báo lỗi và không tạo tag. Bản phát hành chưa có chữ ký nhà phát triển của Apple, nên macOS chặn khi tải về bằng trình duyệt. Chỉ khi tin nguồn tải, hãy giải nén, mở Terminal trong thư mục đó rồi chạy:

```sh
xattr -dr com.apple.quarantine . && bash scripts/install.sh
```

## Gỡ cài đặt

1. Chuyển sang bộ gõ khác.
2. Trong **Cài đặt hệ thống > Bàn phím > Nguồn nhập > Sửa**, chọn VieTy rồi bấm dấu trừ.
3. Chạy `scripts/uninstall.sh`. Lệnh này chuyển VieTy vào Thùng rác và hỏi bạn có muốn xoá cả cài đặt không. Nếu không đọc được trạng thái của VieTy, lệnh sẽ hỏi lại bạn trước khi gỡ.

## Phím tắt và menu

| Phím | Tác dụng |
| --- | --- |
| Control + Shift + Space | Chuyển giữa tiếng Việt và tiếng Anh |
| Control + Shift + Z | Đổi từ đang gõ, hoặc từ vừa gõ xong, giữa chữ có dấu và các phím đã gõ. Nếu từ đã gõ xong, VieTy nhớ lựa chọn này |

Bạn đổi được cả hai phím trong Cài đặt > Phím tắt.

- **Chữ `VI` hoặc `EN` trên thanh menu** cho biết đang gõ tiếng Việt hay tiếng Anh. Bấm vào để đổi. Có thể ẩn đi trong Cài đặt.
- **Menu bộ gõ của macOS** có thêm các mục: kiểu gõ, cách đưa chữ vào ứng dụng đang dùng (tự động, không gạch chân, có gạch chân, tắt) và “Cài đặt VieTy…”.

## Giới hạn đã biết

- **VS Code, Excel và các terminal** luôn có gạch chân ở từ đang gõ. Trong VS Code, cách sửa thẳng đã thử và không hiện dấu.
- **Ứng dụng chưa quen:** từ đầu tiên trong một ô trống có gạch chân.
- **Trang web phản hồi chậm:** nếu gõ nhanh, nhất là ngay sau Backspace, một từ có thể thiếu dấu. Trong mô phỏng, trang trả lời rất chậm (khoảng 0,9 giây) vẫn có lúc bị sửa nhầm chữ, nhưng rất hiếm: vài lần trong 60.000 phiên gõ.
- **Ghostty và Warp** có thể nuốt phím Return ngay sau một từ có gạch chân. Khi đó hãy nhấn Return lần nữa.
- **Ô mật khẩu:** VieTy để nguyên mọi phím. Nếu một ứng dụng giữ Secure Input quá lâu, VieTy hiện cảnh báo trên thanh menu nhưng không tự tắt được.
- **Máy tính từ xa** (AnyDesk, RustDesk, Parallels, Microsoft Remote Desktop): VieTy không can thiệp, và hai phím tắt của VieTy cũng được chuyển thẳng cho ứng dụng. Ở ứng dụng bạn đã tắt VieTy cũng vậy. Hãy dùng bộ gõ trên máy ở xa.
- **Từ trùng mặt chữ:** vài phím gõ vừa là từ tiếng Anh vừa là từ tiếng Việt, ví dụ `list` và `lít`. VieTy dựa vào từ đứng trước nên đôi khi đoán sai, nhất là ở từ đầu tiên. Khi đó hãy dùng phím “đổi lại từ”.
- **Mã có chữ và số trong VNI:** `A4`, `A12`, `U17` được để nguyên. Vì vậy từ chỉ có một chữ in hoa `Ạ`, `Ó`, `Í` cần thêm phím “đổi lại từ”.
- **Sau khi click sang chỗ khác giữa chừng,** từ gõ dở giữ nguyên như đang hiện, kể cả khi đó là từ tiếng Anh, ví dụ `ủe`.
- **Chỉ dùng trên máy đã build.** Bản này không có chữ ký nhà phát triển của Apple, nên gửi sang máy khác thường sẽ bị chặn.
- Chưa có phím tắt chỉ gồm phím bổ trợ (như chỉ Control + Shift), chưa có gõ tắt và chưa có giao diện tiếng Anh.

## Kiểm tra bằng tay

Test tự động dùng ứng dụng giả, nên không thay được việc gõ thử trong ứng dụng thật. Nếu một trường hợp bị lỗi, hãy thử lại với bộ gõ Telex của Apple: nếu cũng lỗi như vậy thì có thể do ứng dụng.

| Mã | Việc cần thử |
| --- | --- |
| A | Gõ `Tieengs Vieetj raats ddepj` chậm, rồi nhanh hết mức |
| B | Gõ `dd`, `aa`, `as`, `oo` ngay đầu một ô trống, rồi gõ thêm từ thứ hai |
| C | Backspace giữa từ rồi sửa dấu; gõ xong từ, nhấn Space, Backspace, rồi phím dấu |
| D | Gõ nửa từ, click chỗ khác, nhấn `s` |
| E | Gõ đè lên từ đang chọn; gõ vào giữa đoạn có sẵn |
| F | `test file office windows cuar tooi` |
| G | Return và Tab ngay sau từ có dấu |
| H | Cmd+A, Cmd+C, Cmd+V, Cmd+Z khi đang gõ dở từ |
| I | Chuyển ứng dụng khi đang gõ dở rồi quay lại |
| J | Dùng hai phím tắt của VieTy khi đang gõ dở từ |
| K | Ký tự gõ bằng Option, ví dụ Option+E rồi E |
| L | Giữ phím `a`, rồi `o`; gõ `user` rồi mũi tên xuống; gõ `isn't`, `didn't` |
| M | Trang web chậm: Backspace, mũi tên hoặc click, rồi gõ ngay một từ có dấu |

| Xong | Ứng dụng | Việc cần thử | Chú ý thêm |
| --- | --- | --- | --- |
| [ ] | TextEdit, Notes, Mail, Messages, Pages | A–L | Tự sửa lỗi, thay thế văn bản |
| [ ] | Safari: trang web, thanh địa chỉ | A–J | Ô trong Google Sheets, ô mật khẩu |
| [ ] | Chrome: trang web | A–M | Google Docs, Sheets, Word trên web |
| [ ] | Chrome: thanh địa chỉ | A–C, F, G | Khi đang hiện gợi ý từ lịch sử |
| [ ] | Word | A–L | Bảng, nhận xét, đầu trang, ô tìm kiếm, hoàn tác |
| [ ] | Excel | A–L | Ô mới, sửa bằng F2, thanh công thức, tên sheet, cột có gợi ý |
| [ ] | PowerPoint, Outlook, OneNote, Teams | A–E, G | Ô tìm kiếm |
| [ ] | VS Code | A–M | Trình soạn thảo, terminal, ô tìm kiếm, bảng lệnh, khung gợi ý |
| [ ] | Zalo, Claude, ChatGPT | A–J, L, M | Return để gửi ngay sau một từ |
| [ ] | Terminal | A–C, F, G | Claude Code, Vim, mật khẩu `sudo` |
| [ ] | Spotlight | A–C, G | Escape, mũi tên, khi đang hiện gợi ý |
| [ ] | Postman, DBeaver, Flameshot | A–E, H | Cmd+C trong Flameshot |
| [ ] | Đổi tên trong Finder, hộp thoại Lưu | A–C, G | |
| [ ] | iPhone Mirroring, AnyDesk | A | Với AnyDesk, VieTy không can thiệp là đúng |
| [ ] | Màn hình khoá, hộp thoại mật khẩu | Chỉ gõ mật khẩu sai để thử | Mỗi phím thêm đúng một dấu chấm |

Kiểm tra hệ thống:

- [ ] Ngủ rồi mở máy, khoá rồi mở khoá, chuyển nhanh người dùng
- [ ] Cập nhật khi các ứng dụng đang mở
- [ ] Bật “Thêm dấu chấm bằng phím cách kép” của macOS
- [ ] Chữ `VI` / `EN` trên thanh menu, từng mục trong menu bộ gõ, mở Cài đặt từ menu
- [ ] Hai phím tắt trong TextEdit, Chrome, VS Code và Terminal
- [ ] macOS không hỏi thêm quyền nào

Khi ghi lại kết quả, hãy ghi tên và phiên bản ứng dụng, phiên bản macOS, và từ đang gõ có gạch chân hay không.

Khi cần tìm lỗi, bật **Cài đặt > Trạng thái > Ghi nhật ký chi tiết trong 10 phút**, rồi xem bằng Console hoặc lệnh dưới đây. Cứ 30 giây nhật ký ghi một lần: tên ứng dụng và số lần VieTy đưa chữ vào theo từng cách. Nhật ký không có chữ bạn gõ hay lúc gõ từng từ.

```sh
log show --last 15m --predicate 'subsystem == "org.viety"'
```

## Tài liệu

- [docs/architecture.md](docs/architecture.md): kiến trúc và lý do của từng lựa chọn.
- [docs/engine-spec.md](docs/engine-spec.md): quy tắc gõ.
- [docs/field-results.md](docs/field-results.md): kết quả đo trên máy thật.

Một phần danh sách từ tiếng Anh lấy từ ESDB (trước đây là SCOWL). Thông báo bản quyền nằm ở [Resources/ESDB-notice.txt](Resources/ESDB-notice.txt) và trong ứng dụng.
