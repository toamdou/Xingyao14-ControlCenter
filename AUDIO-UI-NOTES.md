# Audio HAL UI notes (SpeakerCard / AudioHAL.swift)

Control-center side of the HAL plugin param ABI (design: `XYAudio/HAL-AudioServer-Design.md` §4/§5/§7/§10).
Plugin device: a control `AudioDevice` named **"Xingyao Audio Control"** exposing
`xyMo` (mode), `xyPr` (params), `xySt` (status readback), `xyEn` (enable) — four-char
selectors; all are declared `CFPropertyList` by the plugin, so values travel as CFObjects
(CFNumber / CFData binary plist) in 8-byte slots, with raw-byte fallbacks the plugin also
accepts (pattern mirrors `XYAudio/halplugin/probe.mm`). Params are also persisted to `/Users/Shared/gpu/ctl/audio-params.plist`
(binary plist, same keys) so the plugin can read user values at coreaudiod start.

## Param → UI control → range mapping

All sliders/toggles bind through `TelemetryStore.updateAudioParams`, which clamps to the
ABI range, re-derives 工厂/用户 provenance, pushes `xyPr` debounced ≈120 ms (smoothing is
plugin-side) and persists debounced ≈600 ms. Block sliders are dimmed/disabled while their
On toggle is off (the factory gain/amount is kept as the "when on" preset).

| Param (plist key) | UI control | Range |
|---|---|---|
| `version` | — (always 1) | Int = 1 |
| `masterInDb` | 输出 · 输入增益 slider | −12…+12 dB |
| `masterOutDb` | 输出 · 输出增益 slider | −24…+6 dB |
| `bassOn` / `bassGainDb` | 低音增强 toggle / 低音增益 slider | −12…+15 dB |
| `bassFreqHz` | 低音频率 slider | 30…300 Hz |
| `bassQOct` | 低音带宽 Q slider | 0.3…3 oct |
| `voiceOn` / `voiceGainDb` | 人声增强 toggle / 人声增益 slider | −12…+15 dB |
| `voiceLowHz` / `voiceHighHz` | 人声下限 / 上限 sliders | 200…2000 / 1000…8000 Hz |
| `presenceDb` | 存在感 slider | −6…+12 dB |
| `trebleOn` / `trebleGainDb` | 高音增强 toggle / 高音增益 slider | −12…+15 dB |
| `trebleFreqHz` | 高音频率 slider | 3000…12000 Hz |
| `eqOn` | EQ 开关 toggle | Bool |
| `eqBands[10]` | 10 sliders labelled 31/62/125/250/500/1k/2k/4k/8k/16k Hz | −12…+12 dB each |
| `widthOn` / `widthAmount` | 声场宽度 toggle / 宽度量 slider | 0…1 |
| `widthLowHz` / `widthHighHz` | 宽度下限 / 上限 sliders | 20…1000 / 1000…12000 Hz |
| `surroundOn` / `surroundAmount` | 虚拟环绕 toggle / 环绕量 slider | 0…1 |
| `reverbOn` / `reverbAmount` | 混响 toggle / 混响量 slider | 0…1 |
| `compOn` | 压缩器 toggle | Bool |
| `compLevel` | 压缩量 slider | 0…2 (×) |
| `compFreqHz` | 分频频率 slider | 50…500 Hz |
| `c1ThrDb` / `c1RefDb` | C1 阈值 / 参考 sliders | −60…0 dB |
| `c1Rate` / `c1ReleaseSec` | C1 比率 / 释放 sliders | 0…1 / 0.01…1 s |
| `c2ThrDb` / `c2RefDb` | C2 阈值 / 参考 sliders | −60…0 dB |
| `c2Rate` / `c2ReleaseSec` | C2 比率 / 释放 sliders | 0…1 / 0.01…1 s |
| `attOn` / `attThrDb` | 衰减器 toggle / 衰减阈值 slider | −30…0 dB |
| `drcOn` | DRC toggle | Bool |
| `drcThrDb` / `drcRate` / `drcOutDb` | DRC 阈值 / 比率 / 输出增益 sliders | −80…0 dB / 0…1 / −12…+12 dB |
| `limiterOn` / `limiterThrDb` | 限幅器 toggle / 限幅阈值 slider | −12…0 dB |
| `firOn` | 设备优化滤波器 toggle (+ caption) | Bool |

Mode chips （原声/音乐/电影/游戏/通话 = −1/0/1/2/3) call `Store.setSpeaker`.
Advanced area: current source （工厂值（模式预设）/ 用户值…), 恢复工厂值， and
停用音频驱动（标记+重启coreaudiod）. Status line shows `xySt` route/reason/sampleRate/frames through a tolerant parser
(the plugin's actual keys are route/reason/frames/sampleRate/version/mode/enabled/
tapFormat/lastError; aliases kept case-insensitive — see gaps).

## Factory presets (embedded in `AudioParams.factory(forMode:)`)

Parsed directly from `XYAudio/E005/AudioProfiles/{Music,Movie,Gaming,Communication}.nsx`
(mode layer) and `Devices/1D05E005_InternalSpeakers.nsx` (device layer, shared by all modes).
Per-mode differences are only: bass/treble/voice gains + On states, SpkSurround, StereoWidening,
Reverb, Compressor On. Compressor C1/C2 = −36/−12/0.5/0.15 s and −36/−12/0.5/0.05 s, level 1,
freq 200 Hz in all four files. `eqBands` factory = all zero (the nsx files carry only `EQState`).

Semantic assumptions where the nsx files have no scalar (documented in AudioHAL.swift):
`trebleFreqHz` 8000 (legacy XYDSP centre), `presenceDb` 0 (PresenceGainFactor 0), width band
500–4000 Hz (device VoiceBoost band), `widthAmount`/`surroundAmount` 0.5 mid (no amount fields),
`reverbAmount` 0.316 = linear(−10 dB ReverbGainDB), `attThrDb` −15 (mean of the non-zero entries
of the frequency-dependent attenuator arrays), `limiterThrDb` −1 dB (MasterLimiterState on; legacy
0.88 envelope ≈ −1.1 dB), `drcThrDb` −70 (true nsx factory value; ABI range widened to −80…0),
but `drcOn` = false in all factory presets regardless of DRCState (integrator decision,
`factory_params.hpp` note #12: literal −70 dBFS semantics crush program pending black-box
measurement; user can enable manually), master gains 0
(Master stage; Stream gains are also 0), HpVirtualSurround/Upmix ignored for speakers.

## Routing / fallback logic

`Store.setSpeaker(mode)` is plugin-first, every call re-probes the device list:
plugin present → legacy `XYStop()` first (mutual exclusion), then `xyEn=1`, `xyMo`, `xyPr`
（原声 → `xyMo=−1`, `xyEn=0`). Plugin absent (or a write fails) → legacy path unchanged
(`XYStart`/`XYStop`/`XYValid` from XYDSP, same error texts). Mode switching with untouched
factory params loads the new mode's factory preset; user-customized params survive mode
switches (恢复工厂值 reloads explicitly). App quit does **not** disable the plugin route —
processing lives in coreaudiod by design; only 停用音频驱动 / the watchdog turns it off.

Device-name reading: on Tahoe 26.7.6 string properties are inconsistent (measured with a
probe; see also `XYAudio/halscripts/xy-audiocontrol.swift`): `kAudioDevicePropertyDeviceName`
returns raw UTF-8 bytes + NUL (the classic CFString pattern crashes there), while
`kAudioObjectPropertyName`/Manufacturer/DeviceUID return real CFStrings (size 8 — which is
why the legacy XYDSP `textProp` works for the built-in speaker). `AudioHAL.swift` therefore
discriminates by the size query: non-pointer sizes decode from a byte buffer (strip trailing
NULs, UTF-8 then UTF-16); pointer-sized results try the byte decode first and accept only a
plausible printable string, otherwise fall back to the CFString read — so raw bytes are never
mistaken for a pointer. Discovery is name-first, then any device exposing all four `xy*` selectors.

## Watchdog (generalizes the old XYValid poll, 2 s timer)

- Legacy route: original `XYValid()` behaviour verbatim.
- Plugin route: `xySt` frames must advance; no progress > 2 s while enabled → shared
  disable path. `xySt` read failure counts from the last progress timestamp. If the readback
  has no frames field, successful reads count as liveness (degradation documented below).
- Plugin device present-then-gone while the plugin route is active → same disable path.

Shared disable path (`Store.disableAudioHAL`): best-effort `xyMo=−1` + `xyEn=0`, `XYStop()`,
`speakerMode=−1`, status text set, then the privileged call
**`ControlBridge.disableAudioHALDriver()`** → `touch '/Users/Shared/gpu/audio-hal-off' && killall coreaudiod`
through the existing `runAdmin` (AppleScript administrator) channel. Params install into ctl
when the direct write is rejected uses the same channel
(`ControlBridge.installAudioParamsFile`, one prompt per distinct value; passwordless-777 ctl
needs no prompt). Fully unattended disable without a password prompt would need a privileged
helper/daemon, which the current infra does not provide: if the prompt is cancelled, local
passthrough + off-state still apply, but the marker/restart do not run (status line says so).

## Persistence

Binary plist at `/Users/Shared/gpu/ctl/audio-params.plist`; restored on launch
(ctl first, then the `~/Library/Application Support/XingyaoControlCenter/audio-params.plist`
staging mirror, which is updated on every save so app-side restore survives a cancelled
privileged install — the plugin's ctl copy can lag in that case, see gaps).
Factory reset rewrites the factory preset through the same pipeline.

## Known gaps

- Plugin vs UI ABI details are coordinated by spec only: `xySt` key names are guessed with
  aliases (route/reason/frames/sampleRate/version/mode/enabled families); frames are assumed
  to advance per IOProc tick (silence included) — if the plugin counts only non-silent frames,
  the 2 s stall watchdog would false-trip while paused. Align keys/frame semantics with the plugin.
- Scalarizations above (attenuator/limiter/treble-freq/width band/amounts) are UI-side
  assumptions; the plugin's internal factory scalarization may differ. Factory DRC ships
  disabled (`drcOn=false`, threshold −70 stored unclamped in the widened −80…0 range) pending
  black-box measurement of the APO's DRC reference semantics.
- Verbose `AudioParams` decoding is strict (all version-1 keys required); a hand-edited or
  partial plist fails the whole load and falls back to Music factory.
- No "re-enable HAL driver" button: after 停用音频驱动， re-enable manually by deleting
  `/Users/Shared/gpu/audio-hal-off` and restarting coreaudiod (privileged).
- Legacy route ignores all param sliders (documented in the UI caption); they only persist
  for the plugin route. Legacy availability probe = default output is the 48 kHz VoodooHDA
  speaker (same checks as XYDSP); TCC/format start failures still surface via the old error text.
- Watchdog disable and ctl install may prompt for an administrator password (existing
  runAdmin channel); there is no passwordless emergency path besides enabling ctl 777, and
  the marker lives outside ctl so 777 does not cover it.
