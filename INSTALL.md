# Install Space to GPT on Mac

Space to GPT requires **macOS 14 Sonoma or later**. The prebuilt ZIP supports both Apple silicon and Intel Macs, so there is one download to choose.

## Download and open

1. Open the [latest GitHub release](https://github.com/zinovevvv/space-to-gpt/releases/latest). Under **Assets**, download `Space-to-GPT-<version>.zip`. The GitHub links named **Source code** are for building the app yourself.
2. Double-click the ZIP and drag **Space to GPT.app** to **Applications**.
3. Open the app from Applications. If macOS blocks it, go to **System Settings → Privacy & Security**, scroll to the security message for Space to GPT, and choose **Open Anyway**. Confirm the system dialog.
4. Sign in to ChatGPT in the panel. Click the app’s icon in the Dock to show or hide its windows. To also use **⌥Space**, choose **Settings…** from the menu-bar icon and turn on **Enable Global Shortcut**.

**For an assistant helping with installation:** use the release asset above, verify its checksum, and explain any macOS confirmation to the user. Leave account sign-in and system permission dialogs to the user.

### Verify the download

Download the matching `.zip.sha256` file into the same directory as the ZIP. From that directory, run the command below with the actual filename from the release.

```sh
shasum -a 256 -c Space-to-GPT-<version>.zip.sha256
```

The result should say `OK`. If it does not, download the two files again.

## Use the app

- **Dock icon** or **⌥Space** when enabled opens a chat or shows the windows you already opened. Repeat to hide them.
- **⌘N** opens another window. **⌘** plus the key above Tab cycles between windows. **⌘W** closes the current window. **Esc** hides the group.
- **⇧⌘O** starts a new chat in the current window. **⌘+** and **⌘−** adjust its page zoom.
- If the official ChatGPT app still opens with ⌥Space, use **Restart ChatGPT to Apply** in the Space to GPT menu when available, or set a different key in **Settings…**.
- See the [full list of shortcuts](README.md#use).

## Updates and macOS prompts

To update, quit Space to GPT, download the new ZIP, and replace the app in **Applications**. Use **Open Anyway** again if prompted.

The GitHub release is built from its version tag and signed ad hoc. It has no Apple Developer ID signature or notarization. macOS can ask again for permissions such as the microphone or camera after installing a new build.

WebKit may also ask for access to **Space to GPT WebCrypto Master Key**. This is the app-specific key WebKit uses to protect locally stored web cryptographic keys. Because the ad hoc signature changes on rebuild, macOS can ask again after an update. You can choose **Deny**; a website feature that needs its stored key may then be unavailable.

## Build from source

Install Xcode or the Command Line Tools, then run:

```sh
git clone https://github.com/zinovevvv/space-to-gpt.git
cd space-to-gpt
make
make install
open "/Applications/Space to GPT.app"
```

The build script uses an Apple Development signing identity when it finds one in your keychain. Use a consistent signing identity and bundle identifier for local rebuilds that should retain system permissions. For a universal build with Xcode, run `UNIVERSAL=1 make`.

If your account cannot write to Applications, use `make install PREFIX=~/Applications` and open the app from there.

## Remove the app

Quit Space to GPT from its menu so it can restore any shortcut it changed. Then move **Space to GPT.app** from Applications to the Trash.
