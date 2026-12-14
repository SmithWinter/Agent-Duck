# Âm thanh giao diện (Sound)

App có năm hiệu ứng âm thanh (sound cue) đi kèm bundle, phát qua `NSSound` và tôn
trọng cài đặt hệ thống "Play user interface sound effects".

## Người dùng thấy gì

| Cue | File | Phát khi nào |
|---|---|---|
| `reveal` | `reveal.caf` | Bật agent mode — tiếng "whoosh" + hai nốt nhạc + tiếng thunk rơi đúng lúc mũ chạm đầu (`AgentModeCoordinator.swift:101`); và một cue reveal mềm khi thả file được nhận (`Sources/UserModeView.swift:885`) |
| `stamp` | `stamp.caf` | Tem "TUYỆT MẬT / CLASSIFIED" đóng xuống lúc suit-up (`:106`; ở Reduce Motion phát ở `:129`), và khi tem của thẻ delivered xuất hiện ở agent mode (`Sources/Features/Main/MainCards.swift:247`) |
| `suitDown` | `suit-down.caf` | Tắt agent mode, phát khi mũ bay lên (`:111`; ở Reduce Motion phát ở `:132`) |
| `chime` | `chime.caf` | Conversion giao thành công ở **standard mode** (`Sources/Features/Main/MainCards.swift:244-245`: `if mode == .standard`) |
| `error` | `error.caf` | Thả file bị từ chối hoặc chạy thất bại (`Sources/UserModeView.swift:966`, `:119`) |

Nếu người dùng đã tắt "Play user interface sound effects" trong System Settings,
toàn bộ cue bị bỏ qua (`isUIAudioEnabled`, `SoundCue.swift:49-54`, đọc key
`com.apple.sound.uiaudio.enabled` trong domain `com.apple.systemsound`; thiếu key
thì mặc định là bật).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Sound/SoundCue.swift:4-10` | `enum SoundCue` — 5 cue, raw value là tên file trong `Resources/Sounds` (`suitDown = "suit-down"`) |
| `Sources/Features/Sound/SoundCue.swift:19-70` | `SoundPlayer` — `play(_:)` (`:26-46`) với cache + tập `loading` để không load/play hai lần một cue; volume cố định 0.6 (`:20`); `url(for:)` (`:56-64`) tìm `.caf` rồi `.wav` trong subdirectory `Sounds` của bundle |
| `Resources/Sounds/*.caf` | 5 file âm AAC/CAF: `reveal.caf`, `suit-down.caf`, `stamp.caf`, `chime.caf`, `error.caf`; ship nguyên thư mục nhờ folder reference `Resources/Sounds` ở `project.yml:63-66` |
| `scripts/gen-sounds.py` | Script tự tổng hợp cả 5 file âm từ đầu (sine + envelope, bộ lọc one-pole, noise với seed cố định `SEED = 261106`), render WAV 44.1 kHz/16-bit mono rồi `afconvert` sang AAC trong CAF; kiểm tra peak dưới -3 dBFS trước khi ghi. Chạy `python3 -I scripts/gen-sounds.py` để tái sinh toàn bộ |

## Trạng thái hiện tại

- **Xong:** cả 5 cue đều có file trong `Resources/Sounds`, được gọi ở đúng các
  sự kiện liệt kê ở trên, tôn trọng cài đặt UI sound của macOS và không phát
  ở agent mode cho `chime` (chỉ standard).
- **Chưa:** không có tuỳ chọn tắt/mở âm thanh riêng trong app (chỉ theo cài đặt
  hệ thống); không có test đơn vị cho `SoundPlayer` (phát âm là side effect, không
  có assert).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root.

```bash
# 1. Mọi cue trong enum đều có đúng một file .caf trùng tên trong bundle.
grep -n 'case ' Sources/Features/Sound/SoundCue.swift
# kỳ vọng: reveal, suitDown = "suit-down", stamp, chime, error
ls Resources/Sounds
# kỳ vọng: chime.caf error.caf reveal.caf stamp.caf suit-down.caf
for c in reveal suit-down stamp chime error; do test -f "Resources/Sounds/$c.caf" && echo "ok $c"; done
# kỳ vọng: 5 dòng "ok ..."

# 2. Thư mục Sounds ship nguyên vẹn vào bundle bằng folder reference.
grep -n -A 3 'path: Resources/Sounds' project.yml

# 3. Các vị trí phát cue đúng như bảng trên.
grep -rn 'SoundPlayer.play' Sources -r
# kỳ vọng: reveal/stamp/suitDown ở AgentModeCoordinator, chime + stamp ở MainCards,
#           reveal (1 chỗ) + error (2 chỗ) ở UserModeView

# 4. Cài đặt hệ thống được đọc đúng domain/key.
grep -n 'com.apple.systemsound\|com.apple.sound.uiaudio.enabled' Sources/Features/Sound/SoundCue.swift

# 5. Script sinh âm vẫn khớp tên file với enum (đọc script, không chạy vì nó ghi đè Resources/Sounds).
grep -n 'CUES = \[' -A 7 scripts/gen-sounds.py
# kỳ vọng: 5 tuple ("reveal", ...), ("suit-down", ...), ("stamp", ...), ("chime", ...), ("error", ...)
```

Nếu lệnh 1 cho thấy một cue không có file (hoặc thừa file không cue nào dùng),
tài liệu này đã lệch — kiểm lại `SoundCue.url(for:)` trước khi sửa.
