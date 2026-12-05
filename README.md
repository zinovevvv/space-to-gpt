# Space to GPT

<img src="Resources/AppIcon-1024.png" width="96" alt="Space to GPT app icon">

**Open ChatGPT in a floating window with ⌥Space.**

Space to GPT is an independent macOS app that opens chatgpt.com in a floating panel. Click the Dock icon to show or hide the chat windows. Use the menu-bar icon to enable the global shortcut and adjust it. It works with your existing ChatGPT account.

## Install

**Requires macOS 14 Sonoma or later.** The release ZIP contains a universal app for Apple silicon and Intel Macs.

1. Download the `Space-to-GPT-<version>.zip` asset from the [latest GitHub release](https://github.com/zinovevvv/space-to-gpt/releases/latest).
2. Unzip it and move **Space to GPT.app** to **Applications**.
3. Open Space to GPT. If macOS blocks the first launch, open **System Settings → Privacy & Security**, find **Space to GPT** under Security, and choose **Open Anyway**.
4. Sign in to ChatGPT in the panel. From the menu-bar icon, open **Settings…** and enable **Global Shortcut** to use **⌥Space** from any app.

The prebuilt app is ad hoc signed. macOS may ask you to approve the downloaded app. See [INSTALL.md](INSTALL.md) for checksum verification, updates, permissions, and troubleshooting.

**Installing with an assistant?** Share [this installation guide](https://github.com/zinovevvv/space-to-gpt/blob/main/INSTALL.md) and ask: “Help me install Space to GPT on this Mac.”

## Use

| Action | Shortcut or entry point |
| --- | --- |
| Show or hide all chat windows | Click the Dock icon, or press ⌥Space with **Enable Global Shortcut** turned on. If no windows are open, this opens one. |
| Open another chat window | ⌘N or **New Chat Window** in the menu bar. The new window inherits the current size. |
| Cycle between open windows | Press ⌘ and the physical key above Tab, usually `` ` `` in the US layout. |
| Select files while ChatGPT is loading | Press ⌘V with a copied file or image, click the paperclip, or drop files onto the title bar. They wait there until ChatGPT can accept them. |
| Start a new chat in the current window | ⇧⌘O |
| Close the current window | ⌘W or the red close button |
| Hide the windows | Esc |
| Zoom the page | ⌘+ or ⌘= to zoom in, ⌘− to zoom out |
| Maximize or restore the window | ⌘F, the green button, or a title-bar double-click |
| Reset the window size | ⌘O |
| Go back or forward | ⌘[ or ⌘] |
| Preview a chat image | Click to open it in Quick Look. Option-click to use ChatGPT’s image viewer. |
| Open a ChatGPT link in another window | Right-click it and choose **Open Link in New Window**. |

With the global shortcut enabled, Space to GPT loads the first chat window in the background. The menu-bar icon also offers **Show Chat Windows** or **Hide Chat Windows**, depending on the current Space.

Under **Settings…** (⌘,), you can change shortcuts and choose where downloaded files go. Downloads go to **Downloads** by default. Choose a different folder or select **Ask Every Time** to choose a location for each file. **Open Downloads Folder** opens your selected folder, or the most recent save location when asking each time.

The windows share your sign-in. Hiding them preserves the open conversations and window positions. **Sign Out of Space to GPT…** in Settings clears the app’s ChatGPT website data.

If the official ChatGPT app owns ⌥Space, turn on **Enable Global Shortcut** and choose **Restart ChatGPT to Apply** when it appears. You can also assign another key in **Settings…**. Space to GPT temporarily changes the **Show Mini** entry in ChatGPT’s local keymap when needed. It restores the entry when you disable the feature or quit. Quit Quick Chat before running Space to GPT if both use the same shortcut.

## Build from source

Requires Swift 6 and Apple’s developer tools. Install the Command Line Tools with `xcode-select --install` if needed. Universal builds use Xcode.

```sh
git clone https://github.com/zinovevvv/space-to-gpt.git
cd space-to-gpt
make install
open "/Applications/Space to GPT.app"
```

Use `make` to build into `build/Space to GPT.app` or `make run` to launch the built copy. Use `make install PREFIX=~/Applications` for a per-user installation.

```sh
swift build
QUICKCHAT_SELFTEST=keymap .build/debug/QuickChat
QUICKCHAT_SELFTEST=window-shortcuts .build/debug/QuickChat
```

## Acknowledgments and license

Space to GPT is based on [Quick Chat](https://github.com/shuaibird/Quick-Chat) by **shuaibird**. The original copyright notice, **Copyright (c) 2026 shuaibird**, and the full [MIT license](LICENSE) are included in this repository and in the downloadable app.

Space to GPT is an independent project. ChatGPT is a trademark of OpenAI. The name ChatGPT describes the service this app opens.
