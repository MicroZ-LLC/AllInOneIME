<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · **Tiếng Việt** · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Đây là bản dịch của README tiếng Anh; nếu hai bản có chỗ khác nhau, [bản tiếng Anh](../../README.md) là bản đúng.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="Biểu tượng AllInOneIME">

# AllInOneIME

## Bạn gõ ở đâu, AI bừng sáng ở đó.

**Trong bất kỳ ứng dụng nào, gõ `@` rồi gõ thứ bạn đang có. Danh sách gợi ý việc có thể làm với nó, khả năng cao nhất xếp trước. ⏎ là xong.**

**[Tải xuống](https://allinoneime.com/download)** · **[Hướng dẫn sử dụng](https://allinoneime.com/guide/)** · **[Trang web](https://allinoneime.com)**

[![Bản phát hành](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#cài-đặt)
[![Đã được Apple công chứng](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#cài-đặt)
[![Giấy phép: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Giao việc cho @agent trong Slack, làm việc khác, rồi kết quả tự quay lại ô tin nhắn.">

**Giao việc cho `@agent` trong Slack, làm việc khác, rồi kết quả tự quay lại ô tin nhắn.**

</div>

## Tính năng

- **[Tự động hoàn thành](../input.md#autocomplete-beta-new)**: cứ gõ bình thường. `3+5=` ra `8`, `5 miles` ra kilômét, `3pm PST` ra giờ nơi bạn ở, nhấn `Tab` để chèn. Viết lời hứa kèm thời gian, `Tab` sẽ thêm lời nhắc. Câu đang viết dở cũng được gợi ý tiếp. Đăng nhập rồi bật trong phần cài đặt.
- **Gõ vội một câu, chọn câu hay hơn**: `@improve` trau chuốt, `@translate` dịch và `@reply` trả lời tin nhắn. Bạn cũng có thể chọn đoạn văn bản có sẵn rồi gõ `@`.
- **Muốn nhờ việc gì, gõ `@`**: Đặt câu hỏi, mở ứng dụng, hoặc giao việc cho Claude Code bằng `@agent`. Không phải học lệnh nào: danh sách cho biết `⏎` sẽ làm gì.
- **Tiếng Trung và tiếng Anh, không cần chuyển**: Gõ được tiếng Anh, tiếng Trung (pinyin, song bính, chú âm, ngũ bút, quick), tiếng Pháp, tiếng Hàn và tiếng Hindi.
- **[Lịch sử bảng nhớ tạm](../input.md#clipboard-history-new)**: ⌃V hiện văn bản và hình ảnh bạn vừa sao chép và chèn mục bạn chọn.
- **[Lệnh của riêng bạn](../own-commands.md)**: Thêm lệnh trong phần cài đặt: chỉ dẫn cho AI, chương trình, trang web, đoạn văn bản, hoặc gợi ý từ một chương trình.

## Có gì mới trong 0.8.0

- **[`@agent` trong Slack](../guide/commands/agent.md)**: Claude Code làm việc ngầm và đặt câu trả lời trở lại ô tin nhắn để bạn đọc rồi gửi. Trong các ứng dụng khác, bấm vào tác vụ đã xong để quay lại nơi bạn đã yêu cầu, câu trả lời hiện cạnh con trỏ.
- **[Tiếng Trung sau `@`](../guide/features/typing-chinese.md)** được gõ như ở mọi nơi khác, và ⏎ chèn nguyên các chữ cái, nên một từ tiếng Anh nằm trong câu tiếng Trung mà không cần chuyển. Các chữ như `xswl` chèn bằng ⏎ sẽ được ghi nhớ.
- **Gõ nhầm pinyin khi đang ở tiếng Anh**: chọn các chữ cái, gõ `@`, rồi ⏎ chuyển chúng thành tiếng Trung, ngay trên máy Mac này, không dùng AI.
- **[Khóa bàn phím](../guide/features/clean-keyboard.md)** (từ bảng trên thanh menu) để lau; giữ ổ khóa trên màn hình trong 3 giây để mở khóa.
- **[Cài đặt](../settings.md)** còn năm trang gọn hơn, và một biểu tượng ⓘ nhỏ cho biết tính năng dùng để làm gì.
- **Giao diện mới** cho bảng lệnh, bảng trên thanh menu và phần cài đặt, với con trỏ tỏa ánh sáng dịu.

[Mọi thay đổi](../../CHANGELOG.md)

## Cài đặt

1. [Tải xuống](https://allinoneime.com/download), mở tệp rồi nhấp đúp vào **Install AllInOneIME**. Cần macOS 14 trở lên, chạy chip Apple hoặc Intel.
2. Sau đó thêm AllInOneIME vào nguồn nhập của bạn một lần (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → **English** → AllInOneIME), rồi chuyển sang nó bằng Ctrl+Space. Lần khởi động đầu tiên sẽ xin quyền Accessibility mà nó cần. Cách thêm, lần khởi động đầu, cập nhật, gỡ cài đặt và biên dịch từ mã nguồn: [Chi tiết cài đặt](../install.md).

## Thiết lập AI

Đăng nhập AllInOneIME Cloud để có 200 yêu cầu miễn phí mỗi ngày, hoặc dùng AI của riêng bạn: Claude, Gemini, dịch vụ tương thích OpenAI, Amazon Bedrock, Apple Intelligence trên máy Mac này, hoặc CLI bạn đã có, như Claude Code. [Thiết lập AI](../ai-setup.md)

## Quyền riêng tư

Việc gõ diễn ra ngay trên máy. Văn bản chỉ được gửi đi khi bạn chủ động gửi (phím thực thi trên một lệnh), hoặc với một tính năng bạn đã bật và có nói rõ là gửi văn bản, như tự động hoàn thành, và chỉ đến nhà cung cấp AI hay dịch vụ được nêu cho tính năng đó. Nhật ký không ghi lại những gì bạn gõ. Tự động hoàn thành là ngoại lệ: nó luôn dùng AllInOneIME Cloud, dù bạn chọn AI nào, và mặc định là tắt. [Quyền riêng tư](../privacy.md)

## Xem thêm

- [Hướng dẫn sử dụng](https://allinoneime.com/guide/)
- [Hoạt động trong những ứng dụng nào](../app-support.md)
- [Tài liệu tham khảo chi tiết (tiếng Anh)](../README.md)
- [Câu hỏi thường gặp và khắc phục sự cố](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Cách biên dịch, kiểm thử và thay đổi AllInOneIME: [Chi tiết phát triển](../development.md), và [AGENTS.md](../../AGENTS.md), các quy tắc mà mọi thay đổi phải tuân theo.

## Giấy phép

Copyright © 2026 MicroZ LLC. Mã nguồn được cung cấp theo [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2): được dùng, đọc, sửa và chia sẻ cho mọi mục đích trừ sản phẩm cạnh tranh. Mỗi phiên bản trở thành Apache-2.0 sau hai năm kể từ ngày phát hành. Các phiên bản đến 0.6.1 được phát hành theo GPL-3.0 và vẫn dùng được theo giấy phép đó.

Các thành phần của bên thứ ba (librime và các plugin của nó theo BSD-3-Clause; gói ngôn ngữ tiếng Trung, dữ liệu và script Lua của rime-ice theo GPL-3.0 và dữ liệu của Quick theo LGPL-3.0, không thứ nào nằm trong ứng dụng; dữ liệu của Zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke và rime-essay, cùng của Wubi, rime-wubi, theo LGPL-3.0) được liệt kê trong [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
