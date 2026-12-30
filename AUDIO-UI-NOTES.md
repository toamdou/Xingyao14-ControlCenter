# 扬声器控制

音效由星耀的 48 kHz HAL 插件执行。四个模式采用 Nahimic 风格的本机 DSP。每个模式独立保存到当前用户的偏好设置。原声关闭处理，离开控制中心后 HAL 可以继续运行。程序不录音，也无需为调节音色提升权限。

`SpeakerController` 先切换 `xyMo`，再写入当前档 `xyPr`，比对实际回读后启用 `xyEn`。切档和退出前提交尚未发送的更改。拖动时合并 55 ms 内的写入，停止调整后提交。`xySt` 中的 `engineFrames` 与输入帧分开核对，静音时不将两个计数同时停止视为故障。切换失败时尝试恢复原档。当前输出不是内置扬声器或采样率不匹配时暂停编辑。

在 Nahimic 音效页修改低音后，切到另一档再切回，先前设置应保留。恢复默认只影响当前档。离线输出差异和 HAL 计数无法代替听感验收。

## 实机测试

在未播放音频、当前为原声且系统输出为内置扬声器时，单独编译 `Sources/XingyaoControlCenter/{AudioHAL,SpeakerController}.swift` 和 `Tests/Speaker/main.swift`。以独立测试程序名启动并传入 `--live`。测试会暂时切换四个模式，核对参数、引擎帧、切档保存和恢复默认，结束时回到原声。测试不播放音频。

`bash Tests/offline.sh` 使用模拟设备验证拒写、设备断开、静音与引擎停滞。`bash Tests/live-speaker.sh --live` 执行上述实机测试。请使用独立的测试程序，不要把实机测试入口编进控制中心。
