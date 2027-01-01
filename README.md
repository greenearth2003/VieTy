<img alt="" width="96" src="docs/images/icon.png">

# VieTy

Bộ gõ tiếng Việt cho macOS, gõ Telex hoặc VNI và viết lẫn tiếng Anh thoải mái.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
  <img alt="Cửa sổ cài đặt: kiểu gõ, cách đặt dấu, giữ nguyên từ tiếng Anh và ô gõ thử" width="480" src="docs/images/settings-light.png">
</picture>

## Tính năng

- **Telex và VNI**, đổi ngay trên menu. Đặt dấu kiểu cũ (hòa, thúy) hoặc kiểu mới (hoà, thuý).
- **Viết lẫn tiếng Anh:** `Tieengs Vieetj test file windows` ra `Tiếng Việt test file windows`.
- **Đoán sai thì sửa bằng một phím:** đổi từ vừa gõ giữa có dấu và không dấu. VieTy nhớ lựa chọn đó cho lần sau.
- **Ít gạch chân:** ứng dụng nào hỗ trợ thì chữ hiện thẳng, không có gạch chân khi đang gõ.
- **Cài riêng cho từng ứng dụng**, kể cả tắt hẳn VieTy ở ứng dụng bạn chọn.
- **Riêng tư:** không dùng mạng, không ghi lại chữ bạn gõ, không cần quyền Trợ năng. VieTy chỉ nhớ những từ bạn chủ động đổi, và bạn xoá được chúng.

## Cài đặt

Cần máy Mac chip Apple (M1 trở lên) và macOS 14 trở lên. Mở Terminal rồi chạy:

```sh
curl -fsSL https://raw.githubusercontent.com/greenearth2003/VieTy/main/install.sh | sh
```

Không cần mật khẩu quản trị. Lần đầu, trang cài đặt Bàn phím sẽ tự mở để bạn thêm VieTy:

1. Ở mục **Nguồn nhập** (Input Sources), bấm **Sửa…** (Edit…).
2. Bấm **+**, chọn **Tiếng Việt** (Vietnamese), chọn **VieTy**, rồi bấm **Thêm** (Add).
3. Chọn VieTy ở biểu tượng bộ gõ trên thanh menu.

Không thấy VieTy? Hãy đăng xuất, đăng nhập lại rồi thử lần nữa. Nên tắt các bộ gõ tiếng Việt khác để chữ không bị lặp.

**Cập nhật:** chạy lại đúng lệnh trên. Cài đặt của bạn được giữ nguyên.

## Sử dụng

| Phím | Tác dụng |
| --- | --- |
| Control + Shift + Space | Đổi giữa tiếng Việt và tiếng Anh |
| Control + Shift + Z | Đổi từ vừa gõ giữa có dấu và không dấu |

Chữ **VI** hoặc **EN** trên thanh menu cho biết bạn đang gõ tiếng nào, bấm vào để đổi. Mở menu bộ gõ rồi chọn **Cài đặt VieTy…** để đổi phím tắt và các lựa chọn khác.

## Lưu ý

- VieTy còn mới và chưa được thử kỹ trong nhiều ứng dụng. Nên giữ lại một bộ gõ của Apple để dự phòng.
- VS Code, Excel và Terminal có gạch chân ở từ đang gõ.
- Vài từ giống nhau ở cả hai thứ tiếng, như `list` và `lít`, có thể bị đoán sai. Khi đó hãy nhấn Control + Shift + Z.
- VieTy chưa được Apple công chứng. Hãy cài bằng lệnh ở trên, vì macOS sẽ chặn nếu bạn tải file zip bằng trình duyệt.

## Gỡ cài đặt

Xoá VieTy khỏi mục Nguồn nhập trước, rồi chạy:

```sh
curl -fsSL https://raw.githubusercontent.com/greenearth2003/VieTy/main/install.sh | sh -s uninstall
```

---

Gặp lỗi? [Báo ở đây](https://github.com/greenearth2003/VieTy/issues), kèm tên ứng dụng, các phím bạn gõ và chữ hiện ra. Muốn build từ mã nguồn? Xem [docs/development.md](docs/development.md).

Một phần danh sách từ tiếng Anh lấy từ ESDB, xem [thông báo bản quyền](Resources/ESDB-notice.txt).
