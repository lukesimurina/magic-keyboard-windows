<p align="center">
  <img src="assets/banner.png" alt="Magic Keyboard for Windows" width="100%">
</p>

<p align="center">
  <a href="https://github.com/lukesimurina/magic-keyboard-windows/releases/latest"><img src="https://img.shields.io/github/v/release/lukesimurina/magic-keyboard-windows?style=for-the-badge&color=2F7CF6" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-2F7CF6?style=for-the-badge" alt="Windows 10 and 11">
  <img src="https://img.shields.io/badge/AutoHotkey-v1.1-3DDC84?style=for-the-badge&logo=autohotkey&logoColor=white" alt="AutoHotkey v1.1">
  <img src="https://img.shields.io/github/last-commit/lukesimurina/magic-keyboard-windows?style=for-the-badge&color=555A63" alt="Last commit">
</p>

<p align="center">
  <b>Swap Command and Option, see your battery, and choose what every spare key does.</b><br>
  All from one small icon in your taskbar.
</p>

<p align="center">
  <a href="https://github.com/lukesimurina/magic-keyboard-windows/releases/latest/download/magic-keyboard-windows.zip"><b>⬇️ Download</b></a>
  &nbsp;·&nbsp; <a href="#-install">Install</a>
  &nbsp;·&nbsp; <a href="#%EF%B8%8F-keys">Keys</a>
  &nbsp;·&nbsp; <a href="#-settings">Settings</a>
  &nbsp;·&nbsp; <a href="#-questions">Questions</a>
</p>

---

## ✨ Features

<table>
<tr>
<td width="52%" valign="middle">

**🔀 Command and Option in the right place**<br>
Lines them up with the Windows and Alt keys, and switches on or off instantly.

**🎯 Only your Apple keyboard**<br>
Type on another keyboard and the swap steps aside by itself.

**🔋 Battery at a glance**<br>
The level is one click away, with Windows notifications before it runs out.

**🎛️ Your own shortcuts**<br>
Give F13 to F19 a job, or add keys of your own.

**🚀 Starts with Windows**<br>
Set it once and forget about it.

</td>
<td width="48%" align="center" valign="middle">
<img src="assets/panel.png" alt="The panel, showing battery level and toggles" width="380">
</td>
</tr>
</table>

## 📦 Install

**You need:** Windows 10 or 11, and [AutoHotkey **v1.1**](https://www.autohotkey.com/download/ahk-install.exe) (not v2).

1. Install AutoHotkey v1.1.
2. [Download the ZIP](https://github.com/lukesimurina/magic-keyboard-windows/releases/latest/download/magic-keyboard-windows.zip) and extract it somewhere permanent, such as your Documents folder.
3. Double-click **`KeyboardSwap.ahk`**.
4. Click the blue **⌘** icon in the taskbar. If you can't see it, look under the **^** arrow.

> [!NOTE]
> It adds itself to Windows startup the first time it runs. You can turn that off in the panel.

## ⌨️ Keys

These are the defaults. You can change every one of them in Settings.

| Key | What it does |
|:---:|---|
| <kbd>F13</kbd> | Print Screen |
| <kbd>F14</kbd> | Scroll Lock |
| <kbd>F15</kbd> | Pause / Break |
| <kbd>F16</kbd> | Turn the Command/Option swap on or off |
| <kbd>Shift</kbd> + <kbd>F16</kbd> | Show the battery level |
| <kbd>F17</kbd> | Play / pause |
| <kbd>F18</kbd> | Volume down |
| <kbd>F19</kbd> | Volume up |
| <kbd>Numpad =</kbd> | Insert |

## 🔧 Settings

Click the tray icon, then **Settings**.

<p align="center">
  <img src="assets/settings.png" alt="The settings window" width="440">
</p>

- **Choose your keyboard.** Apple keyboards are found automatically. For anything else, pick it from the list, or click **Detect** and press a letter on it.
- **Change a key.** Pick an action from its list, or choose **Custom shortcut** and press the keys you want it to send.
- **Add a key.** Click **Add a key**, press it, then pick what it should do. You can add up to three.
- **Battery notifications.** Set the two levels you want to be told about.

## 💬 Questions

<details>
<summary><b>Which keyboards does it work with?</b></summary><br>

It's tested with the Magic Keyboard with Numeric Keypad over Bluetooth. Other Apple keyboards are detected too, but they haven't been tested. You can also use the swap and key bindings with other brands. The battery level is only read from Apple keyboards.
</details>

<details>
<summary><b>Can I remap the Fn key?</b></summary><br>

No. Windows doesn't pass the Fn key on to apps, so AutoHotkey never sees it.
</details>

<details>
<summary><b>The keys don't work in one of my apps</b></summary><br>

If that app runs as administrator, Windows blocks the script from changing its keys.
</details>

<details>
<summary><b>The first key press after changing keyboards was wrong</b></summary><br>

The script notices which keyboard you're using as you type. If the very first key you press is Command or Option, it may still use the old layout. Type any letter first.
</details>

<details>
<summary><b>How do I uninstall it?</b></summary><br>

Turn off **Start with Windows** in the panel, click **Exit**, then delete the folder.
</details>

---

<p align="center">Made by <a href="https://github.com/lukesimurina">lukesimurina</a> · <a href="LICENSE">MIT License</a></p>
